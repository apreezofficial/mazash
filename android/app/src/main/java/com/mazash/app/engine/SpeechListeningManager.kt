package com.mazash.app.engine

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import com.mazash.app.data.VerseMatch
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import java.util.Locale

data class ListeningUiState(
    val isListening: Boolean = false,
    val transcript: String = "",
    val audioLevel: Float = 0f,
    val liveMatches: List<VerseMatch> = emptyList(),
    val lockedMatch: VerseMatch? = null,
    val errorMessage: String? = null
)

class SpeechListeningManager(
    private val context: Context,
    private val matcher: VerseMatcher,
    private val scope: CoroutineScope
) {
    private val _state = MutableStateFlow(ListeningUiState())
    val state: StateFlow<ListeningUiState> = _state.asStateFlow()

    private var speechRecognizer: SpeechRecognizer? = null
    private var pauseJob: Job? = null

    fun startLiveListening() {
        stopListening()
        if (!SpeechRecognizer.isRecognitionAvailable(context)) {
            _state.value = ListeningUiState(
                errorMessage = "Speech recognition is unavailable on this device. Type your verse below."
            )
            return
        }

        _state.value = ListeningUiState(isListening = true)

        val recognizer = SpeechRecognizer.createSpeechRecognizer(context)
        speechRecognizer = recognizer
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) = Unit
            override fun onBeginningOfSpeech() = Unit
            override fun onBufferReceived(buffer: ByteArray?) = Unit
            override fun onEndOfSpeech() = Unit
            override fun onEvent(eventType: Int, params: Bundle?) = Unit

            override fun onRmsChanged(rmsdB: Float) {
                val normalized = ((rmsdB + 2f) / 12f).coerceIn(0.05f, 1.0f)
                _state.value = _state.value.copy(audioLevel = normalized)
            }

            override fun onError(error: Int) {
                if (_state.value.lockedMatch == null) {
                    _state.value = _state.value.copy(
                        isListening = false,
                        audioLevel = 0f,
                        errorMessage = "Could not capture speech (code $error). Try again or use Demo Listen."
                    )
                }
            }

            override fun onResults(results: Bundle?) {
                val spoken = results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                if (!spoken.isNullOrBlank()) {
                    handleTranscript(spoken)
                }
                if (_state.value.lockedMatch == null) {
                    val fallback = _state.value.liveMatches.firstOrNull()
                    _state.value = _state.value.copy(
                        isListening = false,
                        audioLevel = 0f,
                        lockedMatch = fallback
                    )
                }
            }

            override fun onPartialResults(partialResults: Bundle?) {
                val spoken = partialResults?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()
                if (!spoken.isNullOrBlank()) {
                    handleTranscript(spoken)
                }
            }
        })

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, Locale.US.toLanguageTag())
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
        }
        recognizer.startListening(intent)
    }

    fun identifyManualText(query: String): List<VerseMatch> {
        val matches = matcher.match(query, limit = 5, minConfidence = 0.22)
        _state.value = ListeningUiState(
            transcript = query,
            liveMatches = matches,
            lockedMatch = matches.firstOrNull()
        )
        return matches
    }

    fun consumeLockedMatch() {
        _state.value = _state.value.copy(lockedMatch = null)
    }

    fun stopListening() {
        pauseJob?.cancel()
        pauseJob = null
        speechRecognizer?.stopListening()
        speechRecognizer?.cancel()
        speechRecognizer?.destroy()
        speechRecognizer = null
        _state.value = _state.value.copy(isListening = false, audioLevel = 0f)
    }

    private fun handleTranscript(spoken: String) {
        val matches = matcher.match(spoken, limit = 4, minConfidence = 0.22)
        _state.value = _state.value.copy(
            transcript = spoken,
            liveMatches = matches
        )

        pauseJob?.cancel()
        pauseJob = scope.launch {
            delay(1650)
            if (_state.value.isListening) {
                val top = _state.value.liveMatches.firstOrNull()
                _state.value = _state.value.copy(lockedMatch = top)
                stopListening()
            }
        }
    }
}
