#pragma once

#include "../renderer.h"
#include "window.h"

#include <Metal/Metal.hpp>

namespace Impacto::Metal {

class Renderer final : public BaseRenderer {
 public:
  void Init() override;
  void Shutdown() override;
#ifndef IMPACTO_DISABLE_IMGUI
  void ImGuiBeginFrame() override;
#endif
  void BeginFrame() override;
  void BeginFrame2D() override;
  void EndFrame() override;
  uint32_t MapSpriteSheet(SpriteSheet const&) override;
  bool LoadSurf(int, int, int) override;
  void UnloadSurf(int) override;
  uint32_t SubmitTexture(TexFmt, uint8_t*, int, int) override;
  int GetSpriteSheetImage(SpriteSheet const&, std::span<uint8_t>) override;
  void FreeTexture(uint32_t) override;
  YUVFrame* CreateYUVFrame(float, float) override;
  NV12Frame* CreateNV12Frame(float, float) override;
  void DrawSprite(const Sprite&, const CornersQuad&, glm::mat4,
                  std::span<const glm::vec4, 4>, glm::vec3, bool, bool,
                  bool) override;
  void DrawMaskedSprite(const Sprite&, const Sprite&, const CornersQuad&,
                        const CornersQuad&, int, int, glm::mat4, glm::mat4,
                        std::span<const glm::vec4, 4>, bool, bool) override;
  void DrawMaskedBinarySprite(const Sprite&, const Sprite&, const CornersQuad&,
                              const CornersQuad&, glm::mat4,
                              std::optional<glm::mat4>,
                              std::span<const glm::vec4, 4>, bool) override;
  void DrawMaskedSpriteOverlay(const Sprite&, const Sprite&, const CornersQuad&,
                               const CornersQuad&, int, int, glm::mat4,
                               glm::mat4, std::span<const glm::vec4, 4>, bool,
                               bool) override;
  void DrawPrimitives(const SpriteSheet&, const SpriteSheet*, ShaderProgramType,
                      std::span<const VertexBufferSprites>,
                      std::span<const uint16_t>, glm::mat4, glm::mat4, bool,
                      TopologyMode, bool) override;
  void DrawCCMessageBox(Sprite const&, Sprite const&, RectF const&, glm::vec4,
                        int, int, float) override;
  void DrawEdgeDetectedSingleSheetFont(const SpriteSheet&, const SpriteSheet*,
      std::span<const VertexBufferSprites>, std::span<const uint16_t>, float,
      float, float, glm::vec2, glm::mat4, glm::mat4) override;
  void DrawCHLCCMenuBackground(const Sprite&, const Sprite&, const RectF&, float) override;
  void DrawBlurredSprite(const Sprite&, const CornersQuad&, glm::mat4,
                         RendererBlurDirection, glm::vec4) override;
  void DrawMosaic(const Sprite&, const CornersQuad, float, glm::mat4,
                  glm::vec4) override;
  void DrawVideoTexture(const YUVFrame&, const RectF&, glm::vec4, bool) override;
  void DrawVideoTexture(const NV12Frame&, const RectF&, glm::vec4, bool) override;
  void DrawSubtitleGlyph(const Sprite&, const CornersQuad&, glm::mat4,
                         glm::vec4) override;
  void CaptureScreencap(Sprite&) override;
  void SetFramebuffer(size_t) override;
  int GetFramebufferTexture(size_t) override;
  void EnableScissor() override;
  void SetScissorRect(RectF const&) override;
  void DisableScissor() override;
  void SetStencilMode(StencilBufferMode) override;
  void ClearStencilBuffer() override;
  void SetBlendMode(RendererBlendMode) override;
  void Clear(glm::vec4) override;

 protected:
  void Flush() override;

 private:
  MetalWindow* MetalWindowInstance = nullptr;
  NS::SharedPtr<MTL::Device> Device;
  NS::SharedPtr<MTL::Library> ShaderLibrary;
  NS::SharedPtr<NS::AutoreleasePool> FramePool;
  uint32_t NextTexture = 1;
};

}  // namespace Impacto::Metal
