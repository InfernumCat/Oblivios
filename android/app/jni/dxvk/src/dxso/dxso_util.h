#pragma once

#include <cstdint>

#include "dxso_common.h"
#include "dxso_decoder.h"

namespace dxvk {

  enum class DxsoBindingType : uint32_t {
    ConstantBuffer,
    Image,
  };

  enum DxsoConstantBuffers : uint32_t {
    VSConstantBuffer = 0,
    VSClipPlanes     = 1,
    VSFixedFunction  = 2,
    VSVertexBlendData = 3,
    VSCount,

    PSConstantBuffer = 0,
    PSFixedFunction  = 1,
    PSShared         = 2,
    PSCount
  };

  // MoltenVK cannot represent 2D, 3D and cube image variables aliased to
  // one Metal texture binding. Reserve one binding per image-dimension
  // variant. Color/depth paths are already aliased in DxsoCompiler here.
  constexpr uint32_t MaxTexturesVS = 4;
  constexpr uint32_t MaxTexturesPS = 16;
  constexpr uint32_t SamplerVariantCount = 3;
  constexpr uint32_t samplerTypeVariant(uint32_t samplerType) {
    return samplerType; // 2D=0, 3D=1, Cube=2
  }

  constexpr uint32_t computeResourceSlotId(
        DxsoProgramType shaderStage,
        DxsoBindingType bindingType,
        uint32_t        bindingIndex) {
    const uint32_t stageOffset =
      (DxsoConstantBuffers::VSCount + MaxTexturesVS * SamplerVariantCount)
      * uint32_t(shaderStage);

    if (bindingType == DxsoBindingType::ConstantBuffer)
      return bindingIndex + stageOffset;
    else // if (bindingType == DxsoBindingType::Image)
      return bindingIndex * SamplerVariantCount + stageOffset
        + (shaderStage == DxsoProgramType::PixelShader ? PSCount : VSCount);
  }

  // Reserve the complete image-variant range even when the option is off.
  constexpr uint32_t getSWVPBufferSlot() {
    return DxsoConstantBuffers::VSCount + MaxTexturesVS * SamplerVariantCount
      + DxsoConstantBuffers::PSCount + MaxTexturesPS * SamplerVariantCount + 1;
  }

  static_assert(computeResourceSlotId(DxsoProgramType::PixelShader,
    DxsoBindingType::Image, MaxTexturesPS - 1) + SamplerVariantCount - 1
    < getSWVPBufferSlot(), "DXSO sampler bindings overlap the SWVP buffer");

  uint32_t RegisterLinkerSlot(DxsoSemantic semantic);

}