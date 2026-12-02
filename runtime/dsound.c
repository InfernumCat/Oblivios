/* DirectSound 8 shim: secondary buffers live in guest memory (so Lock can
 * hand out direct pointers) and are mixed in software on SDL's audio
 * thread. The primary buffer only exists to satisfy the API. */
#include "hcom.h"
#include <SDL2/SDL.h>

#define MIX_RATE 44100
#define MAX_BUFFERS 512

typedef struct {
    uint32_t data;      /* guest address */
    uint32_t size;      /* bytes */
    int refs;           /* shared between duplicates */
} DSData;

typedef struct {
    DSData *d;
    int primary;
    int channels, bits, rate;
    uint16_t format_tag; /* WAVE_FORMAT_PCM or WAVE_FORMAT_IEEE_FLOAT */
    uint32_t flags;
    int32_t volume, pan;
    uint32_t freq;
    double pos;         /* in frames */
    int playing, looping;
    uint32_t guest;     /* guest object */
    int debug_mixed;
    /* IDirectSound3DBuffer (software 3D: distance attenuation + panning) */
    float p3[3], dmin, dmax;
    uint32_t mode3d;    /* DS3DMODE_NORMAL 0, HEADRELATIVE 1, DISABLE 2 */
} DSBuf;

/* IDirectSound3DListener: one per process (there is one primary buffer) */
static struct { float pos[3], vel[3], front[3], top[3], dist_factor, rolloff, doppler; } g_lis = {
    {0, 0, 0}, {0, 0, 0}, {0, 0, 1}, {0, 1, 0}, 1.0f, 1.0f, 1.0f};
#define DSBCAPS_CTRL3D 0x10

static HComClass k_ds8, k_dsb, k_ds3db, k_ds3dl;
static SDL_mutex *g_mix_lock;
static DSBuf *g_bufs[MAX_BUFFERS];
static SDL_AudioDeviceID g_dev;
static float g_master = 1.0f;

static float db_to_amp(int32_t v) {
    if (v <= -10000) return 0.0f;
    return powf(10.0f, (float)v / 2000.0f);
}

/* Oblivion can pass FLT_MAX as an unset DirectSound listener coordinate.
 * Reject non-world values before they overflow distance/pan math. */
static float audio_coord_sanitize(float v) {
    return isfinite(v) && fabsf(v) <= 1000000.0f ? v : 0.0f;
}

static inline float sample_at(DSBuf *b, uint32_t frame, int ch) {
    if (!b->d || !b->d->data || b->channels < 1 || b->channels > 8 ||
        (b->bits != 8 && b->bits != 16 && b->bits != 24 && b->bits != 32)) return 0.0f;
    uint32_t bytes = (uint32_t)b->bits / 8u;
    uint32_t bpf = (uint32_t)b->channels * bytes;
    if (!bpf) return 0.0f;
    uint32_t nframes = b->d->size / bpf;
    if (frame >= nframes) return 0.0f;
    if (ch < 0) ch = 0;
    if (ch >= b->channels) ch = b->channels - 1;
    uint32_t a = b->d->data + frame * bpf + (uint32_t)ch * bytes;
    if (b->format_tag == 3 && b->bits == 32) {
        uint32_t raw = M32(a);
        float value;
        memcpy(&value, &raw, sizeof value);
        return isfinite(value) ? (value < -1.0f ? -1.0f : value > 1.0f ? 1.0f : value) : 0.0f;
    }
    if (b->bits == 8) return ((float)M8(a) - 128.0f) / 128.0f;
    if (b->bits == 16) return (float)(int16_t)M16(a) / 32768.0f;
    if (b->bits == 24) {
        int32_t value = (int32_t)(M8(a) | ((uint32_t)M8(a + 1) << 8) | ((uint32_t)M8(a + 2) << 16));
        if (value & 0x00800000) value |= (int32_t)0xFF000000;
        return (float)value / 8388608.0f;
    }
    return (float)(int32_t)M32(a) / 2147483648.0f;
}

/* Gain and pan (-1..1) of a 3D buffer for the current listener. DirectSound's
 * default (software) model: full volume inside the minimum distance, then
 * min / (min + rolloff * (d - min)), no further change past the maximum. The
 * coordinate system is left-handed (right = top x front). */
static void spatial(const DSBuf *b, float *gain, float *pan) {
    *gain = 1.0f;
    *pan = 0.0f;
    if (!(b->flags & DSBCAPS_CTRL3D) || b->channels != 1 || b->mode3d == 2) return;
    float d[3] = {
        audio_coord_sanitize(b->p3[0]),
        audio_coord_sanitize(b->p3[1]),
        audio_coord_sanitize(b->p3[2])
    };
    if (b->mode3d != 1) {
        for (int i = 0; i < 3; i++)
            d[i] -= audio_coord_sanitize(g_lis.pos[i]);
    }
    /* Use double intermediates: valid but large world coordinates must not
     * overflow float distance and turn the equal-power pan into NaN. */
    double dist2 = (double)d[0] * d[0] + (double)d[1] * d[1] + (double)d[2] * d[2];
    double distd = sqrt(dist2);
    if (!isfinite(distd) || distd > 1000000.0) {
        *gain = 1.0f;
        *pan = 0.0f;
        return;
    }
    float dist = (float)distd;
    float mn = b->dmin > 0.0f ? b->dmin : 1.0f, mx = b->dmax > mn ? b->dmax : mn;
    float dd = dist < mn ? mn : dist > mx ? mx : dist;
    *gain = mn / (mn + g_lis.rolloff * (dd - mn));
    if (dist > 1e-6f) {
        const float *f = g_lis.front, *t = g_lis.top;
        float sf[3] = {audio_coord_sanitize(f[0]), audio_coord_sanitize(f[1]), audio_coord_sanitize(f[2])};
        float st[3] = {audio_coord_sanitize(t[0]), audio_coord_sanitize(t[1]), audio_coord_sanitize(t[2])};
        float r[3] = {st[1] * sf[2] - st[2] * sf[1], st[2] * sf[0] - st[0] * sf[2], st[0] * sf[1] - st[1] * sf[0]};
        double rl2 = (double)r[0] * r[0] + (double)r[1] * r[1] + (double)r[2] * r[2];
        double rl = sqrt(rl2);
        if (isfinite(rl) && rl > 1e-6) {
            double pv = ((double)d[0] * r[0] + (double)d[1] * r[1] + (double)d[2] * r[2]) / ((double)dist * rl);
            if (isfinite(pv)) *pan = pv < -1.0 ? -1.0f : pv > 1.0 ? 1.0f : (float)pv;
        }
    }
}

static void mix_cb(void *ud, Uint8 *stream, int len) {
    (void)ud;
    float *out = (float *)stream;
    int frames = len / (int)(2 * sizeof(float));
    memset(stream, 0, (size_t)len);
    SDL_LockMutex(g_mix_lock);
    for (int k = 0; k < MAX_BUFFERS; k++) {
        DSBuf *b = g_bufs[k];
        if (!b || b->primary || !b->playing || !b->d || !b->d->size) continue;
        if (b->channels < 1 || b->channels > 8 ||
            (b->bits != 8 && b->bits != 16 && b->bits != 24 && b->bits != 32) ||
            (b->format_tag != 1 && !(b->format_tag == 3 && b->bits == 32))) continue;
        uint32_t bpf = (uint32_t)(b->channels * b->bits / 8);
        if (!bpf) continue;
        double nframes = (double)(b->d->size / bpf);
        double step = (double)(b->freq ? b->freq : (uint32_t)b->rate) / MIX_RATE;
        float g3, p3;
        spatial(b, &g3, &p3);
        float vol = db_to_amp(b->volume) * g_master * g3;
        if (!b->debug_mixed) {
            LOG("dsound: MIX first guest=%08x flags=%08x %dch/%dHz/%dbit vol=%d freq=%u loop=%d 3d=%d pos=(%.1f,%.1f,%.1f) listener=(%.1f,%.1f,%.1f) min=%.2f max=%.2f gain=%.6f pan=%.3f", b->guest, b->flags, b->channels, b->rate, b->bits, b->volume, b->freq, b->looping, b->mode3d, b->p3[0], b->p3[1], b->p3[2], g_lis.pos[0], g_lis.pos[1], g_lis.pos[2], b->dmin, b->dmax, g3, p3);
            b->debug_mixed = 1;
        }
        float lv = vol * (b->pan > 0 ? db_to_amp(-b->pan) : 1.0f);
        float rv = vol * (b->pan < 0 ? db_to_amp(b->pan) : 1.0f);
        if (b->flags & DSBCAPS_CTRL3D && b->channels == 1 && b->mode3d != 2) {  /* equal-power pan, centre = unity */
            float a = (p3 + 1.0f) * 0.78539816f;
            lv *= 1.41421356f * cosf(a);
            rv *= 1.41421356f * sinf(a);
        }
        for (int i = 0; i < frames; i++) {
            uint32_t f = (uint32_t)b->pos;
            float l = sample_at(b, f, 0), r = sample_at(b, f, 1);
            out[2 * i] += l * lv;
            out[2 * i + 1] += r * rv;
            b->pos += step;
            if (b->pos >= nframes) {
                if (b->looping) b->pos -= nframes;
                else { b->pos = 0; b->playing = 0; break; }
            }
        }
    }
    SDL_UnlockMutex(g_mix_lock);
    for (int i = 0; i < 2 * frames; i++) {
        /* Never let one invalid 3D coordinate poison the entire output block. */
        if (!isfinite(out[i])) out[i] = 0.0f;
        else if (out[i] > 1.0f) out[i] = 1.0f;
        else if (out[i] < -1.0f) out[i] = -1.0f;
    }
}

static void audio_open(void) {
    if (g_dev) return;
    g_mix_lock = SDL_CreateMutex();
    if (!g_mix_lock) {
        LOG("audio: SDL_CreateMutex failed: %s (continuing silently)", SDL_GetError());
        return;
    }
    SDL_AudioSpec want = {0}, have = {0};
    want.freq = MIX_RATE;
    want.format = AUDIO_F32SYS;
    want.channels = 2;
    want.samples = 1024;
    want.callback = mix_cb;
    rt_host_affinity_begin();  /* SDL's audio thread runs no guest code */
    g_dev = SDL_OpenAudioDevice(NULL, 0, &want, &have, 0);
    rt_host_affinity_end();
    if (!g_dev) {
        LOG("audio: SDL_OpenAudioDevice failed: %s (continuing silently)", SDL_GetError());
    } else {
        LOG("audio: DirectSound mixer ready rate=%d format=%x channels=%u samples=%u",
            have.freq, have.format, have.channels, have.samples);
        SDL_PauseAudioDevice(g_dev, 0);
    }
}

static uint32_t buf_register(DSBuf *b) {
    SDL_LockMutex(g_mix_lock);
    for (int k = 0; k < MAX_BUFFERS; k++)
        if (!g_bufs[k]) { g_bufs[k] = b; break; }
    SDL_UnlockMutex(g_mix_lock);
    b->guest = hcom_new(&k_dsb, b);
    return b->guest;
}

static void buf_destroy(DSBuf *b) {
    SDL_LockMutex(g_mix_lock);
    for (int k = 0; k < MAX_BUFFERS; k++)
        if (g_bufs[k] == b) g_bufs[k] = NULL;
    SDL_UnlockMutex(g_mix_lock);
    if (--b->d->refs == 0) {
        if (b->d->data) gfree(b->d->data);
        free(b->d);
    }
    free(b);
}

/* ---------------- IDirectSoundBuffer8 ---------------- */
#define B ((DSBuf *)hcom_host(ARG(0)))
SHIM(dsb_QueryInterface) {
    /* IDirectSoundBuffer8 / IDirectSoundBuffer: same object. 3D/notify: not supported yet. */
    uint8_t iid[16];
    memcpy(iid, MEM + ARG(1), 16);
    uint32_t d1 = iid[0] | iid[1] << 8 | iid[2] << 16 | (uint32_t)iid[3] << 24;
    if (d1 == 0x279AFA85u || d1 == 0x6825A449u || d1 == 0) { /* IDirectSoundBuffer, IDirectSoundBuffer8, IUnknown */
        hcom_addref(ARG(0));
        M32(ARG(2)) = ARG(0);
        RET(0, 3);
    }
    if (d1 == 0x279AFA86u && (B->flags & DSBCAPS_CTRL3D) && !B->primary) {  /* IDirectSound3DBuffer */
        hcom_addref(B->guest);  /* the view keeps its buffer alive */
        M32(ARG(2)) = hcom_new(&k_ds3db, B);
        RET(0, 3);
    }
    if (d1 == 0x279AFA84u && B->primary) {  /* IDirectSound3DListener */
        hcom_addref(B->guest);
        M32(ARG(2)) = hcom_new(&k_ds3dl, B);
        RET(0, 3);
    }
    LOG("dsound: QueryInterface for unsupported %08x", d1);
    M32(ARG(2)) = 0;
    RET(E_NOINTERFACE_, 3);
}
SHIM(dsb_AddRef) { RET(hcom_addref(ARG(0)), 1); }
SHIM(dsb_Release) {
    uint32_t left;
    DSBuf *b = B;
    if (hcom_release(ARG(0), &left)) buf_destroy(b);
    RET(left, 1);
}
SHIM(dsb_GetCaps) {
    uint32_t p = ARG(1);
    M32(p + 4) = B->flags;
    M32(p + 8) = B->d->size;
    M32(p + 12) = 0;
    M32(p + 16) = 0;
    RET(0, 2);
}
SHIM(dsb_GetCurrentPosition) {
    DSBuf *b = B;
    SDL_LockMutex(g_mix_lock);
    uint32_t bpf = (uint32_t)(b->channels * b->bits / 8);
    uint32_t play = b->primary || !b->d->size ? 0 : ((uint32_t)b->pos * bpf) % b->d->size;
    SDL_UnlockMutex(g_mix_lock);
    uint32_t ahead = b->rate * bpf / 50; /* 20 ms */
    if (ARG(1)) M32(ARG(1)) = play;
    if (ARG(2)) M32(ARG(2)) = b->d->size ? (play + ahead) % b->d->size : 0;
    RET(0, 3);
}
SHIM(dsb_GetFormat) {
    DSBuf *b = B;
    uint32_t p = ARG(1);
    if (p) {
        M16(p) = b->format_tag;
        M16(p + 2) = (uint16_t)b->channels;
        M32(p + 4) = (uint32_t)b->rate;
        M16(p + 12) = (uint16_t)(b->channels * b->bits / 8);
        M32(p + 8) = (uint32_t)b->rate * M16(p + 12);
        M16(p + 14) = (uint16_t)b->bits;
        if (ARG(2) >= 18) M16(p + 16) = 0;
    }
    if (ARG(3)) M32(ARG(3)) = 18;
    RET(0, 4);
}
SHIM(dsb_GetVolume) { M32(ARG(1)) = (uint32_t)B->volume; RET(0, 2); }
SHIM(dsb_GetPan) { M32(ARG(1)) = (uint32_t)B->pan; RET(0, 2); }
SHIM(dsb_GetFrequency) { M32(ARG(1)) = B->freq ? B->freq : (uint32_t)B->rate; RET(0, 2); }
SHIM(dsb_GetStatus) {
    DSBuf *b = B;
    M32(ARG(1)) = (b->playing ? 1u : 0u) | (b->playing && b->looping ? 4u : 0u);
    RET(0, 2);
}
SHIM(dsb_Initialize) { RET(0x88780082u, 3); } /* DSERR_ALREADYINITIALIZED */
SHIM(dsb_Lock) {
    /* (this, offset, bytes, p1, n1, p2, n2, flags) */
    DSBuf *b = B;
    uint32_t size = b->d->size;
    uint32_t off = ARG(1), n = ARG(2), fl = ARG(7);
    if (!size) { RET(0x88780032u, 8); }
    if (fl & 1) { /* DSBLOCK_FROMWRITECURSOR */
        uint32_t bpf = (uint32_t)(b->channels * b->bits / 8);
        off = (((uint32_t)b->pos * bpf) + (uint32_t)b->rate * bpf / 50) % size;
    }
    if (fl & 2) n = size; /* DSBLOCK_ENTIREBUFFER */
    if (n > size) n = size;
    off %= size;
    uint32_t n1 = n <= size - off ? n : size - off;
    M32(ARG(3)) = b->d->data + off;
    M32(ARG(4)) = n1;
    if (ARG(5)) M32(ARG(5)) = n1 < n ? b->d->data : 0;
    if (ARG(6)) M32(ARG(6)) = n - n1;
    RET(0, 8);
}
SHIM(dsb_Play) {
    DSBuf *b = B;
    SDL_LockMutex(g_mix_lock);
    b->playing = 1;
    b->looping = (ARG(3) & 1) != 0;
    b->debug_mixed = 0;
    { static unsigned nplay; if (nplay++ < 96) LOG("dsound: PLAY #%u guest=%08x size=%u ch=%d rate=%d bits=%d flags=%08x volume=%d loop=%d", nplay, b->guest, b->d->size, b->channels, b->rate, b->bits, b->flags, b->volume, b->looping); }
    SDL_UnlockMutex(g_mix_lock);
    RET(0, 4);
}
SHIM(dsb_SetCurrentPosition) {
    DSBuf *b = B;
    uint32_t bpf = (uint32_t)(b->channels * b->bits / 8);
    SDL_LockMutex(g_mix_lock);
    b->pos = bpf ? (double)(ARG(1) / bpf) : 0;
    SDL_UnlockMutex(g_mix_lock);
    RET(0, 2);
}
SHIM(dsb_SetFormat) {
    DSBuf *b = B;
    uint32_t w = ARG(1);
    if (w) {
        b->format_tag = M16(w);
        b->channels = M16(w + 2);
        b->rate = (int)M32(w + 4);
        b->bits = M16(w + 14);
        if (b->format_tag == 0xFFFE && M16(w + 16) >= 22) {
            uint32_t subtype = M32(w + 24);
            if (subtype == 1 || subtype == 3) b->format_tag = (uint16_t)subtype;
        }
        if (b->channels < 1 || b->channels > 8 ||
            (b->bits != 8 && b->bits != 16 && b->bits != 24 && b->bits != 32) ||
            (b->format_tag != 1 && !(b->format_tag == 3 && b->bits == 32)))
            LOG("dsound: SetFormat unsupported tag=%u channels=%d bits=%d rate=%d", b->format_tag, b->channels, b->bits, b->rate);
    }
    RET(0, 2);
}
SHIM(dsb_SetVolume) { B->volume = (int32_t)ARG(1); RET(0, 2); }
SHIM(dsb_SetPan) { B->pan = (int32_t)ARG(1); RET(0, 2); }
SHIM(dsb_SetFrequency) { B->freq = ARG(1); RET(0, 2); }
SHIM(dsb_Stop) {
    SDL_LockMutex(g_mix_lock);
    B->playing = 0;
    SDL_UnlockMutex(g_mix_lock);
    RET(0, 1);
}
SHIM(dsb_Unlock) { RET(0, 5); }
SHIM(dsb_Restore) { RET(0, 1); }
SHIM(dsb_SetFX) { RET(E_NOTIMPL_, 4); }
SHIM(dsb_AcquireResources) { RET(0, 4); }
SHIM(dsb_GetObjectInPath) { RET(E_NOTIMPL_, 5); }
#undef B

static const ShimFn k_dsb_fns[] = {
    shim_dsb_QueryInterface, shim_dsb_AddRef, shim_dsb_Release, shim_dsb_GetCaps, shim_dsb_GetCurrentPosition,
    shim_dsb_GetFormat, shim_dsb_GetVolume, shim_dsb_GetPan, shim_dsb_GetFrequency, shim_dsb_GetStatus,
    shim_dsb_Initialize, shim_dsb_Lock, shim_dsb_Play, shim_dsb_SetCurrentPosition, shim_dsb_SetFormat,
    shim_dsb_SetVolume, shim_dsb_SetPan, shim_dsb_SetFrequency, shim_dsb_Stop, shim_dsb_Unlock,
    shim_dsb_Restore, shim_dsb_SetFX, shim_dsb_AcquireResources, shim_dsb_GetObjectInPath,
};

/* ---------------- IDirectSound3DBuffer / IDirectSound3DListener ----------------
 * Settings apply immediately (DS3D_DEFERRED is treated as DS3D_IMMEDIATE). The
 * view object's host pointer is the DSBuf it belongs to. */
#define V3(a, i) MF32((a) + 4 * (i))
static void put3(uint32_t a, const float *v) { for (int i = 0; i < 3; i++) MF32(a + 4 * i) = v[i]; }
static void get3(uint32_t a, float *v) { for (int i = 0; i < 3; i++) v[i] = MF32(a + 4 * i); }
static void view_release_owner(DSBuf *b) { uint32_t left; if (hcom_release(b->guest, &left)) buf_destroy(b); }
#define L3 SDL_LockMutex(g_mix_lock)
#define U3 SDL_UnlockMutex(g_mix_lock)
SHIM(d3b_QueryInterface) { if (ARG(2)) M32(ARG(2)) = 0; RET(E_NOINTERFACE_, 3); }
SHIM(d3b_AddRef) { RET(hcom_addref(ARG(0)), 1); }
SHIM(d3b_Release) {
    DSBuf *b = hcom_host(ARG(0));
    uint32_t left;
    if (hcom_release(ARG(0), &left)) view_release_owner(b);
    RET(left, 1);
}
SHIM(d3b_GetAllParameters) {
    DSBuf *b = hcom_host(ARG(0));
    uint32_t p = ARG(1);
    memset(MEM + p + 4, 0, 60);
    M32(p) = 64;
    put3(p + 4, b->p3);
    M32(p + 28) = 360; M32(p + 32) = 360;
    MF32(p + 44) = 1.0f;
    MF32(p + 52) = b->dmin; MF32(p + 56) = b->dmax;
    M32(p + 60) = b->mode3d;
    RET(0, 2);
}
SHIM(d3b_GetConeAngles) { if (ARG(1)) M32(ARG(1)) = 360; if (ARG(2)) M32(ARG(2)) = 360; RET(0, 3); }
SHIM(d3b_GetConeOrientation) { MF32(ARG(1)) = 0; MF32(ARG(1) + 4) = 0; MF32(ARG(1) + 8) = 1.0f; RET(0, 2); }
SHIM(d3b_GetConeOutsideVolume) { M32(ARG(1)) = 0; RET(0, 2); }
SHIM(d3b_GetMaxDistance) { DSBuf *b = hcom_host(ARG(0)); MF32(ARG(1)) = b->dmax; RET(0, 2); }
SHIM(d3b_GetMinDistance) { DSBuf *b = hcom_host(ARG(0)); MF32(ARG(1)) = b->dmin; RET(0, 2); }
SHIM(d3b_GetMode) { DSBuf *b = hcom_host(ARG(0)); M32(ARG(1)) = b->mode3d; RET(0, 2); }
SHIM(d3b_GetPosition) { DSBuf *b = hcom_host(ARG(0)); put3(ARG(1), b->p3); RET(0, 2); }
SHIM(d3b_GetVelocity) { memset(MEM + ARG(1), 0, 12); RET(0, 2); }
SHIM(d3b_SetAllParameters) {
    DSBuf *b = hcom_host(ARG(0));
    uint32_t p = ARG(1);
    L3;
    get3(p + 4, b->p3);
    b->dmin = MF32(p + 52); b->dmax = MF32(p + 56);
    b->mode3d = M32(p + 60);
    { static unsigned n3; if (n3++ < 48) LOG("dsound: 3DBUFFER params #%u guest=%08x pos=(%.1f,%.1f,%.1f) min=%.2f max=%.2f mode=%u", n3, b->guest, b->p3[0], b->p3[1], b->p3[2], b->dmin, b->dmax, b->mode3d); }
    U3;
    RET(0, 3);
}
SHIM(d3b_SetConeAngles) { RET(0, 4); }
SHIM(d3b_SetConeOrientation) { RET(0, 5); }
SHIM(d3b_SetConeOutsideVolume) { RET(0, 3); }
SHIM(d3b_SetMaxDistance) { DSBuf *b = hcom_host(ARG(0)); L3; b->dmax = ARGF(1); U3; RET(0, 3); }
SHIM(d3b_SetMinDistance) { DSBuf *b = hcom_host(ARG(0)); L3; b->dmin = ARGF(1); U3; RET(0, 3); }
SHIM(d3b_SetMode) { DSBuf *b = hcom_host(ARG(0)); L3; b->mode3d = ARG(1); U3; RET(0, 3); }
SHIM(d3b_SetPosition) {
    DSBuf *b = hcom_host(ARG(0));
    float x = audio_coord_sanitize(ARGF(1));
    float y = audio_coord_sanitize(ARGF(2));
    float z = audio_coord_sanitize(ARGF(3));
    L3; b->p3[0] = x; b->p3[1] = y; b->p3[2] = z; U3;
    RET(0, 5);
}
SHIM(d3b_SetVelocity) { RET(0, 5); }
static const ShimFn k_d3b_fns[] = {
    shim_d3b_QueryInterface, shim_d3b_AddRef, shim_d3b_Release, shim_d3b_GetAllParameters, shim_d3b_GetConeAngles,
    shim_d3b_GetConeOrientation, shim_d3b_GetConeOutsideVolume, shim_d3b_GetMaxDistance, shim_d3b_GetMinDistance,
    shim_d3b_GetMode, shim_d3b_GetPosition, shim_d3b_GetVelocity, shim_d3b_SetAllParameters, shim_d3b_SetConeAngles,
    shim_d3b_SetConeOrientation, shim_d3b_SetConeOutsideVolume, shim_d3b_SetMaxDistance, shim_d3b_SetMinDistance,
    shim_d3b_SetMode, shim_d3b_SetPosition, shim_d3b_SetVelocity,
};

SHIM(d3l_QueryInterface) { if (ARG(2)) M32(ARG(2)) = 0; RET(E_NOINTERFACE_, 3); }
SHIM(d3l_AddRef) { RET(hcom_addref(ARG(0)), 1); }
SHIM(d3l_Release) {
    DSBuf *b = hcom_host(ARG(0));
    uint32_t left;
    if (hcom_release(ARG(0), &left)) view_release_owner(b);
    RET(left, 1);
}
SHIM(d3l_GetAllParameters) {
    uint32_t p = ARG(1);
    memset(MEM + p + 4, 0, 60);
    M32(p) = 64;
    put3(p + 4, g_lis.pos); put3(p + 16, g_lis.vel); put3(p + 28, g_lis.front); put3(p + 40, g_lis.top);
    MF32(p + 52) = g_lis.dist_factor; MF32(p + 56) = g_lis.rolloff; MF32(p + 60) = g_lis.doppler;
    RET(0, 2);
}
SHIM(d3l_GetDistanceFactor) { MF32(ARG(1)) = g_lis.dist_factor; RET(0, 2); }
SHIM(d3l_GetDopplerFactor) { MF32(ARG(1)) = g_lis.doppler; RET(0, 2); }
SHIM(d3l_GetOrientation) { put3(ARG(1), g_lis.front); put3(ARG(2), g_lis.top); RET(0, 3); }
SHIM(d3l_GetPosition) { put3(ARG(1), g_lis.pos); RET(0, 2); }
SHIM(d3l_GetRolloffFactor) { MF32(ARG(1)) = g_lis.rolloff; RET(0, 2); }
SHIM(d3l_GetVelocity) { put3(ARG(1), g_lis.vel); RET(0, 2); }
SHIM(d3l_SetAllParameters) {
    uint32_t p = ARG(1);
    L3;
    get3(p + 4, g_lis.pos); get3(p + 16, g_lis.vel); get3(p + 28, g_lis.front); get3(p + 40, g_lis.top);
    g_lis.dist_factor = MF32(p + 52); g_lis.rolloff = MF32(p + 56); g_lis.doppler = MF32(p + 60);
    { static unsigned nl; if (nl++ < 32) LOG("dsound: LISTENER params #%u pos=(%.1f,%.1f,%.1f) front=(%.2f,%.2f,%.2f) top=(%.2f,%.2f,%.2f) distance=%.4f rolloff=%.3f doppler=%.3f", nl, g_lis.pos[0],g_lis.pos[1],g_lis.pos[2],g_lis.front[0],g_lis.front[1],g_lis.front[2],g_lis.top[0],g_lis.top[1],g_lis.top[2],g_lis.dist_factor,g_lis.rolloff,g_lis.doppler); }
    U3;
    RET(0, 3);
}
SHIM(d3l_SetDistanceFactor) { g_lis.dist_factor = ARGF(1); LOG("dsound: LISTENER distance factor %.6f",g_lis.dist_factor); RET(0, 3); }
SHIM(d3l_SetDopplerFactor) { g_lis.doppler = ARGF(1); RET(0, 3); }
SHIM(d3l_SetOrientation) {
    L3;
    for (int i = 0; i < 3; i++) { g_lis.front[i] = ARGF(1 + i); g_lis.top[i] = ARGF(4 + i); }
    U3;
    RET(0, 8);
}
SHIM(d3l_SetPosition) {
    float raw[3] = {ARGF(1), ARGF(2), ARGF(3)};
    float pos[3] = {audio_coord_sanitize(raw[0]), audio_coord_sanitize(raw[1]), audio_coord_sanitize(raw[2])};
    L3;
    for (int i = 0; i < 3; i++) g_lis.pos[i] = pos[i];
    {
        static unsigned nl;
        if (nl++ < 32) {
            if (raw[0] != pos[0] || raw[1] != pos[1] || raw[2] != pos[2])
                LOG("dsound: LISTENER ignored invalid position (%.3g,%.3g,%.3g); using (%.1f,%.1f,%.1f)", raw[0],raw[1],raw[2],pos[0],pos[1],pos[2]);
            else
                LOG("dsound: LISTENER position #%u (%.1f,%.1f,%.1f)",nl,pos[0],pos[1],pos[2]);
        }
    }
    U3;
    RET(0, 5);
}
SHIM(d3l_SetRolloffFactor) { L3; g_lis.rolloff = ARGF(1); U3; RET(0, 3); }
SHIM(d3l_SetVelocity) { RET(0, 5); }
SHIM(d3l_CommitDeferredSettings) { RET(0, 1); }
static const ShimFn k_d3l_fns[] = {
    shim_d3l_QueryInterface, shim_d3l_AddRef, shim_d3l_Release, shim_d3l_GetAllParameters, shim_d3l_GetDistanceFactor,
    shim_d3l_GetDopplerFactor, shim_d3l_GetOrientation, shim_d3l_GetPosition, shim_d3l_GetRolloffFactor,
    shim_d3l_GetVelocity, shim_d3l_SetAllParameters, shim_d3l_SetDistanceFactor, shim_d3l_SetDopplerFactor,
    shim_d3l_SetOrientation, shim_d3l_SetPosition, shim_d3l_SetRolloffFactor, shim_d3l_SetVelocity,
    shim_d3l_CommitDeferredSettings,
};
#undef L3
#undef U3
#undef V3

/* ---------------- IDirectSound8 ---------------- */
SHIM(ds_QueryInterface) { hcom_addref(ARG(0)); M32(ARG(2)) = ARG(0); RET(0, 3); }
SHIM(ds_AddRef) { RET(hcom_addref(ARG(0)), 1); }
SHIM(ds_Release) { uint32_t left; hcom_release(ARG(0), &left); RET(left, 1); }
SHIM(ds_CreateSoundBuffer) {
    uint32_t desc = ARG(1);
    DSBuf *b = calloc(1, sizeof *b);
    b->d = calloc(1, sizeof *b->d);
    b->d->refs = 1;
    b->flags = M32(desc + 4);
    b->primary = (b->flags & 1) != 0;
    b->channels = 2; b->bits = 16; b->rate = 44100; b->format_tag = 1;
    b->dmin = 1.0f; b->dmax = 1e9f;  /* DS3D_DEFAULTMINDISTANCE / MAXDISTANCE */
    uint32_t wfx = M32(desc + 16);
    if (wfx) {
        b->format_tag = M16(wfx);
        b->channels = M16(wfx + 2);
        b->rate = (int)M32(wfx + 4);
        b->bits = M16(wfx + 14);
        /* WAVE_FORMAT_EXTENSIBLE stores the actual subtype GUID at +24. */
        if (b->format_tag == 0xFFFE && M16(wfx + 16) >= 22) {
            uint32_t subtype = M32(wfx + 24);
            if (subtype == 1 || subtype == 3) b->format_tag = (uint16_t)subtype;
        }
    }
    if (b->channels < 1 || b->channels > 8 ||
        (b->bits != 8 && b->bits != 16 && b->bits != 24 && b->bits != 32) ||
        (b->format_tag != 1 && !(b->format_tag == 3 && b->bits == 32))) {
        LOG("dsound: unsupported PCM format tag=%u channels=%d bits=%d rate=%d", b->format_tag, b->channels, b->bits, b->rate);
    }
    if (!b->primary) {
        b->d->size = M32(desc + 8);
        b->d->data = gmalloc(b->d->size ? b->d->size : 16);
        memset(MEM + b->d->data, b->bits == 8 ? 0x80 : 0, b->d->size);
    }
    { static unsigned ncreate; if (ncreate++ < 96) LOG("dsound: CREATE #%u size=%u tag=%u ch=%d rate=%d bits=%d flags=%08x primary=%d", ncreate, b->d->size, b->format_tag, b->channels, b->rate, b->bits, b->flags, b->primary); }
    M32(ARG(2)) = buf_register(b);
    RET(0, 4);
}
SHIM(ds_GetCaps) {
    uint32_t p = ARG(1);
    if (!p) {
        LOG("dsound: GetCaps rejected null output pointer");
        RET(0x80070057u, 2); /* E_INVALIDARG */
    }
    uint32_t sz = M32(p);
    /* DSCAPS is 0x60 bytes. The old code trusted dwSize blindly, so a bad
     * guest size could underflow (sz - 4) or memset across the caller's stack
     * frame, tripping the game's /GS cookie during startup. */
    if (sz < 4 || sz > 0x60) {
        LOG("dsound: GetCaps rejected invalid dwSize=%u ptr=%08x", sz, p);
        RET(0x80070057u, 2); /* E_INVALIDARG */
    }
    memset(MEM + p + 4, 0, sz - 4);
    if (sz >= 8)  M32(p + 4) = 0x00000F5F; /* continuous rate, 8/16 bit, mono/stereo, secondary */
    if (sz >= 12) M32(p + 8) = 100;
    if (sz >= 16) M32(p + 12) = 200000;
    TRACE("dsound: GetCaps dwSize=%u", sz);
    RET(0, 2);
}
SHIM(ds_DuplicateSoundBuffer) {
    DSBuf *src = hcom_host(ARG(1));
    DSBuf *b = calloc(1, sizeof *b);
    *b = *src;
    b->d->refs++;
    b->playing = 0;
    b->pos = 0;
    M32(ARG(2)) = buf_register(b);
    RET(0, 3);
}
SHIM(ds_SetCooperativeLevel) { RET(0, 3); }
SHIM(ds_Compact) { RET(0, 1); }
SHIM(ds_GetSpeakerConfig) { M32(ARG(1)) = 4; RET(0, 2); } /* DSSPEAKER_STEREO */
SHIM(ds_SetSpeakerConfig) { RET(0, 2); }
SHIM(ds_Initialize) { RET(0, 2); }
SHIM(ds_VerifyCertification) { M32(ARG(1)) = 0; RET(0, 2); }

static const ShimFn k_ds_fns[] = {
    shim_ds_QueryInterface, shim_ds_AddRef, shim_ds_Release, shim_ds_CreateSoundBuffer, shim_ds_GetCaps,
    shim_ds_DuplicateSoundBuffer, shim_ds_SetCooperativeLevel, shim_ds_Compact, shim_ds_GetSpeakerConfig,
    shim_ds_SetSpeakerConfig, shim_ds_Initialize, shim_ds_VerifyCertification,
};

SHIM(DirectSoundCreate8) {
    static int init;
#if defined(GAME_OBLIVION) && !defined(OBLIVIOS_ENABLE_DIRECTSOUND)
    /* Keep the upstream safety switch available for non-iOS builds. iOS
     * enables the tested SDL/CoreAudio-backed software mixer explicitly. */
    if (ARG(1)) M32(ARG(1)) = 0;
    LOG("DirectSoundCreate: sound disabled (DSERR_NODRIVER)");
    RET(0x88780078u, 3);
#endif
    if (!init) {
        hcom_class_init(&k_ds8, "IDirectSound8", k_ds_fns, sizeof k_ds_fns / sizeof k_ds_fns[0]);
        hcom_class_init(&k_dsb, "IDirectSoundBuffer8", k_dsb_fns, sizeof k_dsb_fns / sizeof k_dsb_fns[0]);
        hcom_class_init(&k_ds3db, "IDirectSound3DBuffer", k_d3b_fns, sizeof k_d3b_fns / sizeof k_d3b_fns[0]);
        hcom_class_init(&k_ds3dl, "IDirectSound3DListener", k_d3l_fns, sizeof k_d3l_fns / sizeof k_d3l_fns[0]);
        audio_open();
        init = 1;
    }
    M32(ARG(1)) = hcom_new(&k_ds8, NULL);
    LOG("DirectSoundCreate8: enabled");
    RET(0, 3);
}

/* IDirectSound (not 8) has the same vtable prefix; Bink and older code create it this way. */
SHIM(DirectSoundCreate) { M32(ARG(1)) = 0; shim_DirectSoundCreate8(c); }
/* (callback, context): one device, the default one */
SHIM(DirectSoundEnumerateA) {
    uint32_t args[4] = {0, gstrdup("Primary Sound Driver"), gstrdup(""), ARG(1)};
    rt_invoke(c, ARG(0), 4, args);
    RET(0, 2);
}

static const ShimDef defs[] = {
    {"DSOUND.dll", "#1", shim_DirectSoundCreate},
    {"DSOUND.dll", "DirectSoundCreate", shim_DirectSoundCreate},
    {"DSOUND.dll", "#2", shim_DirectSoundEnumerateA},
    {"DSOUND.dll", "DirectSoundEnumerateA", shim_DirectSoundEnumerateA},
    {"DSOUND.dll", "#11", shim_DirectSoundCreate8},
    {"DSOUND.dll", "DirectSoundCreate8", shim_DirectSoundCreate8},
    {NULL, NULL, NULL}
};

void dsound_init(void) { rt_register_shims(defs); }
