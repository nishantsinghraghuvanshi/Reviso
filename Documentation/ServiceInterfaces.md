# Service interfaces

| Interface | Contract |
| --- | --- |
| `AIServiceProtocol` | Read `isAvailable` and call `generateText(prompt:)` to request text asynchronously. The call can throw even after an availability check. |
| `VoiceServiceProtocol` | Call `speak(_:)` or `stopSpeaking()` on the main actor. |
| `PersistenceService` | Load and save the library and optional local profile using an injectable UserDefaults instance. |
| `DocumentService` | Read UTF-8 text from a file URL. The service manages security-scoped access while reading and throws if the read fails. |

`AppleIntelligenceService` uses Foundation Models when available on iOS 26 or later. `VoiceAssistantManager` uses AVFoundation for speech playback. `MockAIService` returns a configured result and `MockVoiceService` records calls for tests.
