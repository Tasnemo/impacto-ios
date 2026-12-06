#include "sprites.h"
#include "profile_internal.h"
#include "../io/assetpath.h"
#include "../log.h"
#include "../renderer/renderer.h"
#include "../texture/texture.h"
#include <future>
#include <algorithm>
#include <utility>

namespace Impacto {
namespace Profile {

static Texture LoadTexture(Io::Stream* stream, std::string name) {
  Texture texture{};
  if (!texture.Load(stream)) {
    ImpLog(LogLevel::Error, LogChannel::Profile,
           "Spritesheet {:s} texture could not be imported, using fallback\n",
           name);
    texture.LoadCheckerboard();
  }

  delete stream;

  return texture;
}

static std::pair<double, double> SghdTitleAlphaStats(Texture const& texture) {
  int const cropWidth = std::min(texture.Width, 1920);
  int const cropHeight = std::min(texture.Height, 1080);
  uint64_t alphaPixels = 0;
  uint64_t alphaSum = 0;
  uint64_t pixels = 0;
  int const channels = texture.Format == TexFmt_RGBA ? 4
                       : texture.Format == TexFmt_RGB ? 3
                                                       : 1;
  for (int y = 0; y < cropHeight; ++y) {
    for (int x = 0; x < cropWidth; ++x) {
      size_t const offset = (static_cast<size_t>(y) * texture.Width + x) * channels;
      uint8_t const alpha = channels == 4 ? texture.Buffer[offset + 3] : 255;
      alphaPixels += alpha > 0;
      alphaSum += alpha;
      pixels++;
    }
  }
  return {pixels == 0 ? 0.0 : 100.0 * alphaPixels / pixels,
          pixels == 0 ? 0.0 : static_cast<double>(alphaSum) / pixels};
}

static void LogSghdTitleTexture(Texture const& texture, Io::AssetPath const& path,
                                uint32_t textureId, double coverage, double mean) {
  if (path.Mount != "system" || path.Id != 30) return;
  ImpLog(LogLevel::Debug, LogChannel::TextureLoad,
         "SGHD TitleTexture archive={} entry={} success={} fourcc=0x{:08x} "
         "format={} decoded=({}, {}) texture={} alphaCoverage={:.3f} "
         "meanAlpha={:.3f}\n",
         path.Mount, path.Id, texture.LoadSucceeded, texture.SourceFourCC,
         static_cast<int>(texture.Format), texture.Width, texture.Height,
         textureId, coverage, mean);
}

void LoadSpritesheets() {
  EnsurePushMemberOfType("SpriteSheets", LUA_TTABLE);

  std::vector<std::tuple<std::string, std::future<Texture>>> futures;

  PushInitialIndex();
  while (PushNextTableElement() != 0) {
    std::string name(EnsureGetKey<std::string>());

    SpriteSheet& sheet = SpriteSheets[name];
    sheet.DesignWidth = EnsureGetMember<float>("DesignWidth");
    sheet.DesignHeight = EnsureGetMember<float>("DesignHeight");
    sheet.ScriptHandled = TryGetMember<bool>("ScriptHandled") == true;
    sheet.Path = EnsureGetMember<Io::AssetPath>("Path");

    if (sheet.ScriptHandled) {
      sheet.Texture = Renderer->MapSpriteSheet(sheet);
    } else {
      Io::Stream* stream;
      IoError err = sheet.Path.Open(&stream);
      if (err != IoError_OK) {
        ImpLog(LogLevel::Fatal, LogChannel::Profile,
               "Could not open spritesheet {:s}\n", name);
        Window->Shutdown();
      }

      futures.emplace_back(std::tuple(
          name, std::async(std::launch::async, LoadTexture, stream, name)));
    }
    Pop();
  }

  for (auto& [name, future] : futures) {
    SpriteSheet& sheet = SpriteSheets[name];
    Texture texture = future.get();
    auto const [coverage, mean] = SghdTitleAlphaStats(texture);
    uint32_t const textureId = texture.Submit();
    LogSghdTitleTexture(texture, sheet.Path, textureId, coverage, mean);
    sheet.Texture = textureId;
  }

  Pop();

  EnsurePushMemberOfType("Sprites", LUA_TTABLE);

  PushInitialIndex();
  while (PushNextTableElement() != 0) {
    std::string name(EnsureGetKey<std::string>());

    Sprite& sprite = Sprites[name];
    sprite.Sheet = EnsureGetMember<SpriteSheet>("Sheet");
    sprite.Bounds = EnsureGetMember<RectF>("Bounds");
    if (!TryGetMember<glm::vec2>("BaseScale", sprite.BaseScale))
      sprite.BaseScale = glm::vec2(1.0f);

    Pop();
  }

  Pop();
}

}  // namespace Profile
}  // namespace Impacto
