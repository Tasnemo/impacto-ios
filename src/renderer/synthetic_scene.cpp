#include "synthetic_scene.h"

#include "renderer.h"
#include "../log.h"

#ifdef IMPACTO_IOS
#include <glad/glad.h>

#include <array>
#include <cstdint>

namespace Impacto {

void RenderSyntheticSceneFrame() {
  static bool initialized = false;
  static uint64_t frameCount = 0;
  static Sprite textureSprite;

  if (!initialized) {
    std::array<uint8_t, 4 * 4 * 4> pixels{};
    for (size_t y = 0; y < 4; ++y) {
      for (size_t x = 0; x < 4; ++x) {
        const size_t p = (y * 4 + x) * 4;
        const bool bright = ((x + y) % 2) == 0;
        pixels[p + 0] = bright ? 255 : 32;
        pixels[p + 1] = bright ? 190 : 80;
        pixels[p + 2] = bright ? 32 : 220;
        pixels[p + 3] = 255;
      }
    }
    SpriteSheet sheet(4.0f, 4.0f);
    sheet.Texture = Renderer->SubmitTexture(TexFmt_RGBA, pixels.data(), 4, 4);
    textureSprite = Sprite(sheet, 0.0f, 0.0f, 4.0f, 4.0f);
    initialized = true;

    auto glString = [](GLenum name) -> const char* {
      const auto* value = glGetString(name);
      return value ? reinterpret_cast<const char*>(value) : "unknown";
    };
    ImpLog(LogLevel::Info, LogChannel::Render,
           "IOS_SYNTHETIC_SCENE_GL vendor={} renderer={} version={} glsl={}\n",
           glString(GL_VENDOR), glString(GL_RENDERER), glString(GL_VERSION),
           glString(GL_SHADING_LANGUAGE_VERSION));
  }

  ++frameCount;
  Renderer->BeginFrame2D();
  Renderer->Clear({0.035f, 0.055f, 0.12f, 1.0f});
  Renderer->DrawQuad({80.0f, 80.0f, 520.0f, 280.0f},
                     {0.92f, 0.16f, 0.18f, 1.0f});
  Renderer->DrawQuad({650.0f, 160.0f, 430.0f, 360.0f},
                     {0.12f, 0.82f, 0.38f, 1.0f});
  Renderer->DrawQuad({1160.0f, 90.0f, 520.0f, 260.0f},
                     {0.18f, 0.38f, 0.95f, 1.0f});
  Renderer->DrawSprite(textureSprite, {880.0f, 620.0f, 160.0f, 160.0f});
  Renderer->EndFrame();

  if (frameCount == 1) {
    ImpLog(LogLevel::Info, LogChannel::Render,
           "IOS_SYNTHETIC_SCENE_SUCCESS vendor={} renderer={} version={} "
           "glsl={} frame_count={}\n",
           reinterpret_cast<const char*>(glGetString(GL_VENDOR)),
           reinterpret_cast<const char*>(glGetString(GL_RENDERER)),
           reinterpret_cast<const char*>(glGetString(GL_VERSION)),
           reinterpret_cast<const char*>(glGetString(GL_SHADING_LANGUAGE_VERSION)),
           frameCount);
  }
}

}  // namespace Impacto
#else
namespace Impacto {
void RenderSyntheticSceneFrame() {}
}  // namespace Impacto
#endif
