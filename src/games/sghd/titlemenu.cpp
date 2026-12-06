#include "titlemenu.h"

#include "../../inputsystem.h"
#include "../../log.h"
#include "../../mem.h"
#include "../../profile/games/sghd/titlemenu.h"
#include "../../profile/scriptvars.h"
#include "../../profile/game.h"
#include "../../profile/fonts.h"
#include "../../renderer/renderer.h"
#include "../../text/text.h"
#include "../../vm/interface/input.h"

#include <array>
#include <cmath>
#include <cstdint>

namespace Impacto {
namespace UI {
namespace SGHD {

using namespace Impacto::Profile::SGHD::TitleMenu;
using namespace Impacto::Profile::ScriptVars;
using namespace Impacto::Vm::Interface;

void TitleMenu::Show() {
  if (State == Hidden) State = Shown;
}

void TitleMenu::Hide() {
  if (State == Shown) State = Hidden;
  LoggedArtworkAlpha = -1.0f;
}

void TitleMenu::Update(float dt) {
  if (GetFlag(SF_TITLEMODE)) {
    Show();
  } else {
    Hide();
  }
  // Tracked every frame (not only while polling) so Render never uses a
  // stale mode for the title-art alpha.
  bool const mainMenu = ScrWork[SW_TITLEMODE] == MainMenuMode;
  InMainMenu = mainMenu;
  if (PollFramesLeft <= 0) return;
  PollFramesLeft--;
  if (Pending) return;
  if (std::optional<int> choice = ReadInput(mainMenu))
    Pending = Decision{mainMenu, *choice};
}

void TitleMenu::ResetCursor() {
  Pending.reset();
  Cursor = 0;
  while (Cursor < (int)Items.size() - 1 && !Items[Cursor].Enabled) Cursor++;
}

std::optional<int> TitleMenu::Poll(bool mainMenuMode) {
  PollFramesLeft = PollFrames;
  if (!Pending) return std::nullopt;
  Decision const decision = *Pending;
  Pending.reset();
  // a confirm latched in the other phase belongs to a poll that has ended
  if (decision.MainMenu != mainMenuMode) return std::nullopt;
  return decision.Choice;
}

void TitleMenu::MoveCursor(int direction) {
  int const count = (int)Items.size();
  for (int step = 1; step < count; step++) {
    int const next = Cursor + direction * step;
    if (next < 0 || next >= count) return;
    if (Items[next].Enabled) {
      Cursor = next;
      return;
    }
  }
}

std::optional<int> TitleMenu::ReadInput(bool mainMenuMode) {
  bool const confirm = (PADinputButtonWentDown & PAD1A) != 0;
  bool const click = (PADinputMouseWentDown & PAD1A) != 0;

  if (!mainMenuMode) {
    if (confirm || click) return -1;
    return std::nullopt;
  }

  if (Items.empty()) return std::nullopt;
  if (PADinputButtonRepeatDown & PAD1DOWN) MoveCursor(1);
  if (PADinputButtonRepeatDown & PAD1UP) MoveCursor(-1);

  std::optional<int> hovered;
  for (int i = 0; i < (int)Items.size(); i++) {
    if (Items[i].Enabled && Items[i].Bounds.ContainsPoint(Input::CurMousePos))
      hovered = i;
  }
  if (hovered && Input::CurMousePos != Input::PrevMousePos) Cursor = *hovered;

  if (click && hovered) {
    Cursor = *hovered;
    return Items[Cursor].ChoiceId;
  }
  if (confirm && Items[Cursor].Enabled) return Items[Cursor].ChoiceId;
  return std::nullopt;
}

// The original Steam title is assembled from TITLE_CHIP.DDS and a Bink 2
// animated movie. The movie is not yet supported, but the static atlas art is
// available as system.mpk entry 30 and must be drawn by this menu. The script's
// LoadBackground call targets the album bank and is not the title backdrop.
static void DrawFallbackText(const char* text, glm::vec2 center,
                             float fontSize, uint32_t color) {
  auto const fontIt = Profile::Fonts.find("Default");
  if (fontIt == Profile::Fonts.end() || !fontIt->second) return;
  Fonts::Font* font = fontIt->second;
  auto const glyphs = TextLayoutPlainString(
      text, *font, fontSize, {color, 0x101827}, 1.0f, center,
      TextAlignment::Center);
  font->DrawProcessedText(glyphs, 1.0f, Fonts::RendererOutlineMode::Full);
}

void TitleMenu::Render() {
  if (State != Shown) return;

  float const w = Profile::Game::DesignWidth;
  float const h = Profile::Game::DesignHeight;
  // W2119 is the script's press-start fade counter. The Steam script resets
  // it while transitioning to the main menu and then marks the menu ready
  // with SW_TITLEMODE == MainMenuMode. At that point the title must remain
  // opaque; otherwise the first story background shows through the menu.
  float const alpha = InMainMenu
                          ? 1.0f
                          : glm::clamp(ScrWork[SW_TITLEDISPCT] / 32.0f,
                                       0.0f, 1.0f);
  size_t spritesDrawn = 0;
  static uint64_t drawOrder = 0;
  const uint64_t titleDrawOrder = ++drawOrder;

  // TITLE_CHIP.DDS region 0,0,1920,1080 is the real Steam backdrop:
  // grid, logo, ornamental gears and copyright are already embedded.
  if (PreviewBackgroundSprite) {
    // TITLE_CHIP has transparent margins. Clear the previous story frame
    // first, otherwise those margins expose the first-scene background and
    // make the title appear to be missing.
    Renderer->DrawQuad(RectF(0, 0, w, h),
                       glm::vec4(0.025f, 0.04f, 0.075f, 1.0f));
    Renderer->DrawSprite(*PreviewBackgroundSprite, RectF(0, 0, w, h),
                         glm::vec4(1.0f, 1.0f, 1.0f, alpha));
    spritesDrawn++;
  } else {
    // Visible only when the Steam texture isn't present.
    Renderer->DrawQuad(RectF(0, 0, w, h),
                       glm::vec4(0.025f, 0.04f, 0.075f, alpha));
    DrawFallbackText("STEINS;GATE", {w * 0.5f, h * 0.3f},
                     82.0f, 0xF5F5EF);
  }

  // Log after everything is drawn, so `sprites` counts the menu chips too.
  // Alpha is logged in quarter steps (plus 0 and 1) to expose a stalled or
  // mis-scaled fade without one line per fade frame.
  auto const logArtwork = [&]() {
    bool const endpoint = alpha <= 0.0f || alpha >= 1.0f;
    if (std::abs(LoggedArtworkAlpha - alpha) < (endpoint ? 0.0001f : 0.25f))
      return;
    LoggedArtworkAlpha = alpha;
    int const sheetId = PreviewBackgroundSprite
                            ? static_cast<int>(PreviewBackgroundSprite->Sheet.Path.Id)
                            : -1;
    int const surfaceId = PreviewBackgroundSprite
                              ? static_cast<int>(PreviewBackgroundSprite->Sheet.Texture)
                              : -1;
    glm::ivec2 const textureSize =
        PreviewBackgroundSprite
            ? Renderer->GetSpriteSheetDimensions(PreviewBackgroundSprite->Sheet)
            : glm::ivec2{0, 0};
    ImpLog(LogLevel::Debug, LogChannel::Render,
           "TitleArt sheet={} sprites={} background={} surface={} alpha={:.3f} "
           "mainMenu={} design=({}, {}) texture=({}, {}) drawOrder={}\n",
           sheetId, spritesDrawn, sheetId, surfaceId, alpha, InMainMenu,
           PreviewBackgroundSprite ? PreviewBackgroundSprite->Sheet.DesignWidth : 0,
           PreviewBackgroundSprite ? PreviewBackgroundSprite->Sheet.DesignHeight : 0,
           textureSize.x, textureSize.y, titleDrawOrder);
  };

  if (!InMainMenu) {
    // Reference Steam screenshot: a small, muted prompt above the logo,
    // not a full-width dialog or a compatibility-preview banner.
    DrawFallbackText("Press Enter", {w * 0.508f, h * 0.586f},
                     35.0f, 0xB8A7A0);
    logArtwork();
    return;
  }

  constexpr std::array<const char*, 5> labels{
      "START", "LOAD", "EXTRA", "CONFIG", "HELP"};

  for (size_t i = 0; i < Items.size(); ++i) {
    Item const& item = Items[i];
    RectF const& bounds = item.Bounds;
    bool const selected = (int)i == Cursor && item.Enabled;

    // The reference Steam screenshot has a thin orange stripe beside every
    // menu chip, not a thick border around the selected item's rectangle.
    Renderer->DrawQuad(
        RectF(bounds.X + 4.0f, bounds.Y + 4.0f, 8.0f, 46.0f),
        selected ? glm::vec4(1.0f, 0.43f, 0.06f, 1.0f)
                 : glm::vec4(0.96f, 0.39f, 0.05f, 0.97f));

    // The owner's side-by-side screenshots established that the right-hand
    // column of atlas crops contains dark text on pale chips, matching the
    // Steam title. The left column appeared white on gold in Round 8.
    std::optional<Sprite> const& sprite =
        item.SelectedSprite ? item.SelectedSprite : item.NormalSprite;
    if (sprite) {
      // Keep hitboxes at their measured positions; offset only the art so
      // its left edge follows the orange stripe, like the Steam version.
      Renderer->DrawSprite(
          *sprite, bounds.GetPos() + glm::vec2(20.0f, 0.0f),
          glm::vec4(1.0f, 1.0f, 1.0f, alpha));
      spritesDrawn++;
    } else if (i < labels.size()) {
      // No duplicate text when the native Steam chips are available.
      DrawFallbackText(labels[i],
                       {bounds.X + bounds.Width * 0.5f, bounds.Y},
                       34.0f, item.Enabled ? 0xFFFFFF : 0xB9C2CF);
    }

    if (selected && CursorSprite)
      Renderer->DrawSprite(*CursorSprite,
                           bounds.GetPos() + CursorOffset,
                           glm::vec4(1.0f, 1.0f, 1.0f, alpha));
  }

  // Reference Steam menu shows a compact key legend at lower left.
  // (Its original tiny controller icons are not yet mapped.)
  DrawFallbackText("SELECT    ENTER    BACK",
                    {w * 0.165f, h - 67.0f}, 20.0f, 0xFFFFFF);
  logArtwork();
}

}  // namespace SGHD
}  // namespace UI
}  // namespace Impacto
