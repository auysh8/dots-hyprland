import QtQuick

/**
 * Mistral's chat completions API is OpenAI-compatible: same SSE shape,
 * same tool/function-calling protocol. Reuse the OpenAI strategy so Mistral
 * gets the same streaming, tool-call and error handling.
 */
OpenAiApiStrategy {
    // Intentionally empty: endpoint, auth, request building and response
    // parsing are all inherited from OpenAiApiStrategy.
}
