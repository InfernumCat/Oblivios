#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include "LBMetalProbe.h"

/*
 * Native Metal bring-up probe.
 *
 * This deliberately does not depend on SDL, Vulkan, MoltenVK, or DXVK.
 * It verifies that the iOS process can create a Metal device, allocate a
 * render-target texture, encode a render pass, submit it, and complete it.
 * It is a diagnostic milestone, not yet the game's D3D9 renderer.
 */
extern "C" int ios_metal_probe_run(void) {
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        if (!device) {
            NSLog(@"[LBMetal] FAIL: MTLCreateSystemDefaultDevice returned nil");
            return 0;
        }

        NSLog(@"[LBMetal] DEVICE name=%@", device.name);

        id<MTLCommandQueue> queue = [device newCommandQueue];
        if (!queue) {
            NSLog(@"[LBMetal] FAIL: newCommandQueue returned nil");
            return 0;
        }

        MTLTextureDescriptor *desc =
            [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
                                                               width:16
                                                              height:16
                                                           mipmapped:NO];
        desc.usage = MTLTextureUsageRenderTarget;
        desc.storageMode = MTLStorageModePrivate;

        id<MTLTexture> target = [device newTextureWithDescriptor:desc];
        if (!target) {
            NSLog(@"[LBMetal] FAIL: render-target allocation returned nil");
            return 0;
        }

        MTLRenderPassDescriptor *pass = [MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture = target;
        pass.colorAttachments[0].loadAction = MTLLoadActionClear;
        pass.colorAttachments[0].storeAction = MTLStoreActionStore;
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0.035, 0.055, 0.085, 1.0);

        id<MTLCommandBuffer> command = [queue commandBuffer];
        if (!command) {
            NSLog(@"[LBMetal] FAIL: commandBuffer returned nil");
            return 0;
        }

        id<MTLRenderCommandEncoder> encoder = [command renderCommandEncoderWithDescriptor:pass];
        if (!encoder) {
            NSLog(@"[LBMetal] FAIL: renderCommandEncoder returned nil");
            return 0;
        }

        [encoder endEncoding];
        [command commit];
        [command waitUntilCompleted];

        if (command.status != MTLCommandBufferStatusCompleted) {
            NSLog(@"[LBMetal] FAIL: command status=%ld error=%@",
                  (long)command.status, command.error.localizedDescription ?: @"none");
            return 0;
        }

        NSLog(@"[LBMetal] PASS: offscreen render pass completed (16x16 BGRA8)");
        return 1;
    }
}
