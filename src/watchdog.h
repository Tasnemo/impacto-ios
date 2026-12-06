#pragma once

#include <cstdint>

namespace Impacto::Watchdog {

enum class Phase : uint32_t {
  Idle,
  VmUpdate,
  DialogueVoiceOpen,
  DialogueAudioCreate,
  DialogueAudioPlay,
  AudioUpdate,
  AudioChannelUpdate,
  AudioBufferFill,
  Render,
  WindowSwap,
};

void Start();
void Stop();
void Tick();
Phase SetPhase(Phase phase);
Phase CurrentPhase();
const char* PhaseName(Phase phase);

class PhaseScope {
 public:
  explicit PhaseScope(Phase phase) : Previous(SetPhase(phase)) {}
  ~PhaseScope() { SetPhase(Previous); }
  PhaseScope(const PhaseScope&) = delete;
  PhaseScope& operator=(const PhaseScope&) = delete;

 private:
  Phase Previous;
};

}  // namespace Impacto::Watchdog
