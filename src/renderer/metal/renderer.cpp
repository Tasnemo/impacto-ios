#define NS_PRIVATE_IMPLEMENTATION
#define MTL_PRIVATE_IMPLEMENTATION

#include "renderer.h"

#include "impacto_metal_shader_bindings.h"

#include "../../log.h"

#include <algorithm>
#include <cstring>

namespace Impacto::Metal {

void Renderer::Init() {
  if (IsInit) return;
  MetalWindowInstance = new MetalWindow();
  Window = MetalWindowInstance;
  MetalWindowInstance->Init();
  Device = NS::TransferPtr(MTL::CreateSystemDefaultDevice());
  NS::Error* ShaderError = nullptr;
  auto* ShaderName = NS::String::string("impacto", NS::UTF8StringEncoding);
  auto* ShaderExtension = NS::String::string("metallib", NS::UTF8StringEncoding);
  auto* ShaderPath = NS::Bundle::mainBundle()->pathForResource(ShaderName, ShaderExtension);
  ShaderLibrary = NS::TransferPtr(Device && ShaderPath
                                      ? Device->newLibrary(ShaderPath, &ShaderError)
                                      : nullptr);
  if (ShaderLibrary) {
    ImpLog(LogLevel::Info, LogChannel::Render, "MetalShaders functions={}\n",
           ShaderLibrary->functionNames()->count());
  } else {
    ImpLog(LogLevel::Error, LogChannel::Render,
           "MetalShaders functions=0 load_failed\n");
  }
  IsInit = true;
  ImpLog(LogLevel::Info, LogChannel::Render,
         "Metal stub backend initialized device={}\n", Device.get() != nullptr);
}

void Renderer::Shutdown() {
  if (FramePool) {
    FramePool.reset();
  }
  if (MetalWindowInstance) {
    MetalWindowInstance->Shutdown();
    delete MetalWindowInstance;
    MetalWindowInstance = nullptr;
  }
  Window = nullptr;
  ShaderLibrary.reset();
  Device.reset();
  IsInit = false;
}

#ifndef IMPACTO_DISABLE_IMGUI
void Renderer::ImGuiBeginFrame() {}
#endif

void Renderer::BeginFrame() {
  if (!FramePool) {
    FramePool = NS::TransferPtr(NS::AutoreleasePool::alloc());
    FramePool->init();
  }
}
void Renderer::BeginFrame2D() {}
void Renderer::EndFrame() {
  Flush();
  if (FramePool) {
    FramePool.reset();
  }
}

uint32_t Renderer::MapSpriteSheet(SpriteSheet const&) { return 0; }
bool Renderer::LoadSurf(int, int, int) { return false; }
void Renderer::UnloadSurf(int) {}
uint32_t Renderer::SubmitTexture(TexFmt, uint8_t*, int, int) {
  return NextTexture++;
}
int Renderer::GetSpriteSheetImage(SpriteSheet const&, std::span<uint8_t> out) {
  std::fill(out.begin(), out.end(), uint8_t{0});
  return 0;
}
void Renderer::FreeTexture(uint32_t) {}
YUVFrame* Renderer::CreateYUVFrame(float, float) { return nullptr; }
NV12Frame* Renderer::CreateNV12Frame(float, float) { return nullptr; }

void Renderer::DrawSprite(const Sprite&, const CornersQuad&, glm::mat4,
                          std::span<const glm::vec4, 4>, glm::vec3, bool, bool,
                          bool) {}
void Renderer::DrawMaskedSprite(const Sprite&, const Sprite&, const CornersQuad&,
                                const CornersQuad&, int, int, glm::mat4,
                                glm::mat4, std::span<const glm::vec4, 4>, bool,
                                bool) {}
void Renderer::DrawMaskedBinarySprite(const Sprite&, const Sprite&,
                                      const CornersQuad&, const CornersQuad&,
                                      glm::mat4, std::optional<glm::mat4>,
                                      std::span<const glm::vec4, 4>, bool) {}
void Renderer::DrawMaskedSpriteOverlay(const Sprite&, const Sprite&,
                                       const CornersQuad&, const CornersQuad&,
                                       int, int, glm::mat4, glm::mat4,
                                       std::span<const glm::vec4, 4>, bool,
                                       bool) {}
void Renderer::DrawPrimitives(const SpriteSheet&, const SpriteSheet*,
                              ShaderProgramType,
                              std::span<const VertexBufferSprites>,
                              std::span<const uint16_t>, glm::mat4, glm::mat4,
                              bool, TopologyMode, bool) {}
void Renderer::DrawCCMessageBox(Sprite const&, Sprite const&, RectF const&,
                                glm::vec4, int, int, float) {}
void Renderer::DrawEdgeDetectedSingleSheetFont(
    const SpriteSheet&, const SpriteSheet*, std::span<const VertexBufferSprites>,
    std::span<const uint16_t>, float, float, float, glm::vec2, glm::mat4,
    glm::mat4) {}
void Renderer::DrawCHLCCMenuBackground(const Sprite&, const Sprite&,
                                       const RectF&, float) {}
void Renderer::DrawBlurredSprite(const Sprite&, const CornersQuad&, glm::mat4,
                                 RendererBlurDirection, glm::vec4) {}
void Renderer::DrawMosaic(const Sprite&, const CornersQuad, float, glm::mat4,
                          glm::vec4) {}
void Renderer::DrawVideoTexture(const YUVFrame&, const RectF&, glm::vec4, bool) {}
void Renderer::DrawVideoTexture(const NV12Frame&, const RectF&, glm::vec4, bool) {}
void Renderer::DrawSubtitleGlyph(const Sprite&, const CornersQuad&, glm::mat4,
                                 glm::vec4) {}
void Renderer::CaptureScreencap(Sprite&) {}
void Renderer::SetFramebuffer(size_t) {}
int Renderer::GetFramebufferTexture(size_t) { return 0; }
void Renderer::EnableScissor() {}
void Renderer::SetScissorRect(RectF const&) {}
void Renderer::DisableScissor() {}
void Renderer::SetStencilMode(StencilBufferMode) {}
void Renderer::ClearStencilBuffer() {}
void Renderer::SetBlendMode(RendererBlendMode) {}
void Renderer::Clear(glm::vec4) {}
void Renderer::Flush() {}

}  // namespace Impacto::Metal
