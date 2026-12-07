#include "watchdog.h"

#include "impacto.h"
#include "log.h"

#include <atomic>
#include <chrono>
#if IMPACTO_HAVE_THREADS
#include <thread>
#endif

namespace Impacto::Watchdog {
namespace {
using Clock = std::chrono::steady_clock;
std::atomic<uint64_t> TickCounter = 0;
std::atomic<uint32_t> ActivePhase = static_cast<uint32_t>(Phase::Idle);
std::atomic<int64_t> PhaseEnteredMs = 0;
std::atomic<bool> Running = false;
#if IMPACTO_HAVE_THREADS
std::thread WatchdogThread;
#endif

int64_t NowMs() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             Clock::now().time_since_epoch())
      .count();
}

#if IMPACTO_HAVE_THREADS
void Run() {
  uint64_t lastTick = TickCounter.load();
  int64_t stalledSince = NowMs();
  int reportedPhase = -1;
  while (Running.load()) {
    const int64_t sleepStart = NowMs();
    std::this_thread::sleep_for(std::chrono::milliseconds(250));
    const int64_t now = NowMs();
    // Times only the sleep: a 250 ms sleep that took seconds means this
    // thread was not scheduled either, so the stall was not confined to the
    // main loop (evidence of a process/system stall, not proof on its own).
    if (now - sleepStart > 3000) {
      ImpLog(LogLevel::Warning, LogChannel::General,
             "Watchdog: own thread delayed seconds={} (stall not confined to "
             "the main loop)\n",
             (now - sleepStart) / 1000);
    }
    const uint64_t tick = TickCounter.load();
    if (tick != lastTick) {
      lastTick = tick;
      stalledSince = now;
      reportedPhase = -1;
      continue;
    }
    if (now - stalledSince < 10000) continue;
    const Phase phase = CurrentPhase();
    const int phaseId = static_cast<int>(phase);
    if (phaseId == reportedPhase) continue;
    reportedPhase = phaseId;
    ImpLog(LogLevel::Warning, LogChannel::General,
           "Watchdog: main loop stalled seconds={} phase={} phaseEnteredAgo={}\n",
           (now - stalledSince) / 1000, PhaseName(phase),
           (now - PhaseEnteredMs.load()) / 1000);
  }
}
#endif
}  // namespace

const char* PhaseName(Phase phase) {
  switch (phase) {
    case Phase::Idle: return "Idle";
    case Phase::VmUpdate: return "VmUpdate";
    case Phase::DialogueVoiceOpen: return "DialogueVoiceOpen";
    case Phase::DialogueAudioCreate: return "DialogueAudioCreate";
    case Phase::DialogueAudioPlay: return "DialogueAudioPlay";
    case Phase::AudioUpdate: return "AudioUpdate";
    case Phase::AudioChannelUpdate: return "AudioChannelUpdate";
    case Phase::AudioBufferFill: return "AudioBufferFill";
    case Phase::Render: return "Render";
    case Phase::WindowSwap: return "WindowSwap";
  }
  return "Unknown";
}

// Without thread support (e.g. Emscripten without pthreads) the phase markers
// stay as cheap stores and no watchdog thread runs.
void Start() {
#if IMPACTO_HAVE_THREADS
  if (Running.exchange(true)) return;
  PhaseEnteredMs.store(NowMs());
  TickCounter.store(0);
  ActivePhase.store(static_cast<uint32_t>(Phase::Idle));
  WatchdogThread = std::thread(Run);
#endif
}

void Stop() {
#if IMPACTO_HAVE_THREADS
  if (!Running.exchange(false)) return;
  if (WatchdogThread.joinable()) WatchdogThread.join();
#endif
}

void Tick() { TickCounter.fetch_add(1, std::memory_order_relaxed); }

Phase CurrentPhase() {
  return static_cast<Phase>(ActivePhase.load(std::memory_order_relaxed));
}

Phase SetPhase(Phase phase) {
  const Phase previous = CurrentPhase();
  ActivePhase.store(static_cast<uint32_t>(phase), std::memory_order_relaxed);
  PhaseEnteredMs.store(NowMs(), std::memory_order_relaxed);
  return previous;
}
}  // namespace Impacto::Watchdog
