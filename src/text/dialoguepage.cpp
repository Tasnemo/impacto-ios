#include "dialoguepage.h"

#include "textparser.h"

#include "../profile/configsystem.h"
#include "../profile/dialogue.h"
#include "../profile/games/chlcc/dialoguebox.h"
#include "../profile/vm.h"

#include "../ui/ui.h"
#include "../data/tipssystem.h"

#include "../hud/waiticondisplay.h"
#include "../hud/autoicondisplay.h"
#include "../hud/skipicondisplay.h"
#include "../hud/nametagdisplay.h"
#include "../hud/tipsnotification.h"

#include "../audio/audiostream.h"
#include "../audio/audiosystem.h"
#include "../audio/audiochannel.h"
#include "../watchdog.h"

namespace Impacto {
using namespace Impacto::Profile::Dialogue;
using namespace Impacto::Profile::ScriptVars;

DialoguePage::State DialoguePage::GetState() const {
  using enum State;

  if (Typewriter.Direction == AnimationDirection::In) {
    if (Typewriter.IsOut()) return Initial;
    if (Typewriter.IsPlaying() || !TextIsFullyOpaque()) return Showing;

    // Typewriter is in
    return Shown;

  } else {
    if (Typewriter.IsPlaying()) return Hiding;

    // Text fade animation is out
    return Hidden;
  }
}

void DialoguePage::Init() {
  Profile::Dialogue::Configure();

  AutoIconDisplay::Init();
  SkipIconDisplay::Init();

  DialoguePages.reserve(PageCount);
  for (int pageId = 0; pageId < PageCount; pageId++) {
    DialoguePage& page = DialoguePages.emplace_back(pageId);

    page.Glyphs.reserve(MaxPageSize);

    page.FadeAnimation.DurationIn = FadeInDuration;
    page.FadeAnimation.DurationOut = FadeOutDuration;
    page.FadeAnimation.SkipOnSkipMode = true;

    page.Typewriter.DurationIn = 1.0f;
    page.Typewriter.DurationOut = TextFadeOutDuration;
    page.Typewriter.SkipOnSkipMode = true;
  }
}

void DialoguePage::Clear() {
  TextPage::Clear();

  Name.clear();
  RenderName = false;

  AudioId.reset();
  VoicePlaybackActive = false;
  CurrentStringAddress.reset();

  CurrentLineTop = 0.0f;
  CurrentLineTopMargin = 0.0f;

  AdvanceMethod = AdvanceMethodType::Skip;
  DebugTextLogged = false;
}

void DialoguePage::AddString(Vm::Sc3VmThread* ctx, std::optional<int> voiceId,
                             bool acted, int animId, int charId) {
  CurrentStringAddress = {ctx->ScriptBufferId, ctx->IpOffset};
  AudioId = voiceId;
  VoicePlaybackActive = false;

  CharacterId = charId;
  ScrWork[Id + SW_ANIME0CHANO] = charId;

  AnimationId = std::min(acted ? animId : charId, 31);

  const size_t typeWriterStart = Glyphs.size();

  DialogueTextParserInst.ParseString(*this, ctx);
  ParallelStartGlyphCount = DialogueTextParserInst.ParallelStartGlyphs.size();
  ++DialogueMessageGeneration;
  DebugTextLogged = false;

  RenderName = ScrWork[SW_MESNAMEID0 + Id] != NO_NAME || !Name.empty();

  // resetting typewriter for a new line and setting new params
  Typewriter.Reset(AnimationDirection::In);
  Typewriter.SetFirstGlyph(typeWriterStart);
  Typewriter.SetGlyphCount(Glyphs.size() - typeWriterStart);
  Typewriter.SetParallelStartGlyphs(DialogueTextParserInst.ParallelStartGlyphs);
}

void DialoguePage::PlayLine() {
  VoicePlaybackActive = false;
  Typewriter.Start(AudioId.has_value());
  if (AudioId.has_value()) {
    Io::Stream* stream;
    IoError err;
    {
      Watchdog::PhaseScope phase(Watchdog::Phase::DialogueVoiceOpen);
      err = Io::VfsOpen("voice", *AudioId, &stream);
    }

    Audio::AudioStream* audioStream = nullptr;
    const bool playAudio = (err == IoError_OK && !GetFlag(SF_MESALLSKIP));
    if (playAudio) {
      Watchdog::PhaseScope phase(Watchdog::Phase::DialogueAudioCreate);
      audioStream = Audio::AudioStream::Create(stream);
    }

    CurrentVoiceCharacterId = AnimationId;
    if (audioStream) {
      {
        Watchdog::PhaseScope phase(Watchdog::Phase::DialogueAudioPlay);
        Audio::Channels[Audio::AC_VOICE0]->Play(
            std::unique_ptr<Audio::AudioStream>(audioStream), false, 0.0f);
      }
      const auto state = Audio::Channels[Audio::AC_VOICE0]->GetState();
      VoicePlaybackActive = state == Audio::ACS_Playing ||
                            state == Audio::ACS_FadingIn ||
                            state == Audio::ACS_FadingOut;
    }
  }

  // A missing or stopped voice must never turn a message into a long silent
  // voice wait.  SyncVoice remains useful when playback really started; the
  // typewriter already has its own fail-open path for a stream that later
  // stops or reports a decode error.
  AutoWaitTime = static_cast<float>(Typewriter.GetGlyphCount());
  if (AdvanceMethod == AdvanceMethodType::AutoForwardSyncVoice) {
    // A missing/stopped voice skips the voice-specific wait altogether.
    AutoWaitTime = VoicePlaybackActive ? AutoWaitTime * 2.0f : 0.0f;
  }

  SetBounds();
}

void DialoguePage::Update(float dt) {
  if (GetFlag(SF_UIHIDDEN)) return;
  if ((ScrWork[SW_GAMESTATE] & 4) != 0) return;

  Typewriter.Update(dt);
  Typewriter.UpdateOpacity(Glyphs, RubyChunks, dt);

  if (Typewriter.IsPlaying() || Typewriter.IsIn()) {
    if (!SyncAutoModeEnabled || SyncAutoTime <= 0.0f) {
      if (AdvanceMethod == AdvanceMethodType::AutoForwardSyncVoice) {
        const float speed = AutoWaitTime > Typewriter.GetGlyphCount()
                                ? Profile::ConfigSystem::TextSpeed
                                : Profile::ConfigSystem::AutoSpeed;
        AutoWaitTime = std::max(0.0f, AutoWaitTime - speed * dt);
      } else if (TextIsFullyOpaque() &&
                 (AdvanceMethod == AdvanceMethodType::AutoForward ||
                  AutoModeEnabled)) {
        AutoWaitTime = std::max(
            0.0f, AutoWaitTime - Profile::ConfigSystem::AutoSpeed * dt);
      }
    } else {
      SyncAutoTime = std::max(0.0f, SyncAutoTime - dt);
    }
  }

  const State visibilityState = GetState();
  const bool shouldHide =
      visibilityState == State::Hiding || visibilityState == State::Hidden;
  if (RenderName && !shouldHide) {
    DialogueBoxInst->ShowName();
  } else {
    DialogueBoxInst->HideName();
  }

  DialogueBoxInst->Update(dt);
  FadeAnimation.Update(dt);
  WaitIconInst->Update(dt);
}

void DialoguePage::Move(const glm::vec2 relativeOffset) {
  TextPage::Move(relativeOffset);

  for (ProcessedTextGlyph& glyph : Name) {
    glyph.Move(relativeOffset);
  }
}

void DialoguePage::Render(const float alpha,
                          const RendererOutlineMode outlineMode) {
  // dialogue text
  if (GetFlag(SF_UIHIDDEN)) return;
  if (FadeAnimation.IsOut()) return;

  // Log one compact snapshot per message before the text gate. This keeps
  // real-data bring-up actionable without logging message contents.
  // an empty page is itself a suspect for invisible text: say so explicitly
  if (!DebugTextLogged && Glyphs.empty()) {
    ImpLog(LogLevel::Debug, LogChannel::Render,
           "DialogueText page {:d}: glyphs=0 (nothing parsed into this page)\n",
           Id);
    DebugTextLogged = true;
  }
  if (!DebugTextLogged && !Glyphs.empty()) {
    const auto& first = Glyphs.front();
    const auto& modeInfo = GetTextModeInfo();
    const int debugWinType =
        ScrWork[SW_MESWIN0TYPE + Profile::Vm::ScrWorkMesStructSize * Id];
    ImpLog(LogLevel::Debug, LogChannel::Render,
           "DialogueText page {:d}: glyphs={} first=({:.1f},{:.1f},{:.1f},{:.1f}) "
           "opacity={:.3f} color=0x{:06x} winType=0x{:04x} "
           "modeWindow=({:.1f},{:.1f}) maxWidth={:.1f} fontTexture={} lines={} bounds=({:.1f},{:.1f},{:.1f},{:.1f})\n",
           Id, Glyphs.size(), first.DestRect.X, first.DestRect.Y,
           first.DestRect.Width, first.DestRect.Height, first.Opacity,
           first.Colors.TextColor, debugWinType, modeInfo.WindowPos.x,
           modeInfo.WindowPos.y, modeInfo.MaxLineWidth,
           DialogueFont ? DialogueFont->GetDebugSheetTextureId() : 0u,
           LineCount, Bounds.X, Bounds.Y,
           Bounds.Width, Bounds.Height);
    DebugTextLogged = true;
  }

  glm::vec4 opacityTint(1.0f);
  opacityTint.a = glm::smoothstep(0.0f, 1.0f, FadeAnimation.Progress) * alpha;

  const int winType =
      ScrWork[SW_MESWIN0TYPE + Profile::Vm::ScrWorkMesStructSize * Id];
  const bool windowIsVisible = (winType & +MesWinTypeBit::DontDrawWindow) == 0;
  if (windowIsVisible) {
    const NameInfo nameInfo{
        .RenderWindow = RenderName,
        .NameId = ScrWork[SW_MESNAMEID0 + Id] == NO_NAME
                      ? std::nullopt
                      : std::optional(ScrWork[SW_MESNAMEID0 + Id]),
        .Name = Name,
    };
    DialogueBoxInst->Render(GetMode(), nameInfo, opacityTint);
  }

  // TODO: Figure out what's up with text box coloring
  glm::vec4 col = glm::vec4(1.0f);  // ScrWorkGetColor(SW_MESWINDOW_COLOR);
  col.a = opacityTint.a;

  glm::vec2 pos = glm::vec2(ScrWork[SW_MESWIN0POSX_OFS + 2 * Id],
                            ScrWork[SW_MESWIN0POSY_OFS + 2 * Id]);
  if (ScrWork[SW_MESWIN0TYPE + Profile::Vm::ScrWorkMesStructSize * Id] &
      +MesWinTypeBit::UseScrWorkPos) {
    pos += DialogueBoxInst.get()->GetScrWorkPos() - GetTextModeInfo().WindowPos;
  }

  if ((winType & 1 << 5) == 0) {
    if (RenderName) {
      DialogueFont->DrawProcessedText(Name, opacityTint.a, opacityTint.a,
                                      outlineMode, pos);
    }

    DialogueFont->DrawProcessedText(Glyphs, opacityTint.a, opacityTint.a,
                                    outlineMode, pos);
    for (const RubyChunk& chunk : RubyChunks) {
      DialogueFont->DrawProcessedText(chunk.Text, opacityTint.a, opacityTint.a,
                                      outlineMode, pos);
    }
  }

  if ((winType & 1 << 7) == 0 &&
      (WaitIconDrawableWithoutTextbox || windowIsVisible)) {
    const glm::vec2 waitIconPos =
        pos +
        (Glyphs.empty() ? glm::vec2() : Glyphs.back().DestRect.BottomRight());
    WaitIconInst->Render(waitIconPos, col);
  }

  AutoIconDisplay::Render(col);
  SkipIconDisplay::Render(col);
}

void DialoguePage::Hide() { FadeAnimation.StartOut(); }

void DialoguePage::Show() { FadeAnimation.StartIn(true); }

void DialoguePage::PushBacklogEntry() {
  if (!CurrentStringAddress.has_value() || GetFlag(SF_REVADDDISABLE) ||
      (ScrWork[SW_MESWIN0TYPE + Profile::Vm::ScrWorkMesStructSize * Id] &
       +MesWinTypeBit::DontAddToBacklog)) {
    return;
  }

  UI::BacklogMenuPtr->AddMessage(*CurrentStringAddress, AudioId, AnimationId);
}

RectF DialoguePage::SetBounds() {
  if (Glyphs.empty()) return Bounds = RectF{};
  TextPage::SetBounds();

  if (!Name.empty()) {
    Bounds = RectF::Coalesce(Bounds, GetTextBounds(Name));
  }

  return Bounds;
}

}  // namespace Impacto
