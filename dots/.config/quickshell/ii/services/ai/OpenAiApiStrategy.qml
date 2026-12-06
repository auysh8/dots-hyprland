import QtQuick

ApiStrategy {
    property bool isReasoning: false
    property var pendingToolCalls: ({})
    property bool toolCallEmitted: false
    property string rawErrorBuffer: ""

    function reset() {
        isReasoning = false;
        pendingToolCalls = ({});
        toolCallEmitted = false;
        rawErrorBuffer = "";
    }

    function accumulateToolCall(tc) {
        const idx = tc.index ?? 0;
        if (!pendingToolCalls[idx]) {
            pendingToolCalls[idx] = { id: "", name: "", arguments: "" };
        }
        const target = pendingToolCalls[idx];
        if (tc.id) target.id = tc.id;
        if (tc.function?.name) target.name += tc.function.name;
        if (tc.function?.arguments) target.arguments += tc.function.arguments;
    }

    function takeFirstToolCall() {
        const indices = Object.keys(pendingToolCalls).sort((a, b) => Number(a) - Number(b));
        for (let i = 0; i < indices.length; i++) {
            const call = pendingToolCalls[indices[i]];
            if (!call || !call.name) continue;
            let args = {};
            try {
                args = call.arguments && call.arguments.length > 0 ? JSON.parse(call.arguments) : {};
            } catch (e) {
                console.log("[AI] OpenAI: Could not parse tool arguments:", e);
                args = {};
            }
            pendingToolCalls = ({});
            return { name: call.name, args: args, id: call.id };
        }
        pendingToolCalls = ({});
        return null;
    }
    
    function buildEndpoint(model: AiModel): string {
        // console.log("[AI] Endpoint: " + model.endpoint);
        return model.endpoint;
    }

    function buildRequestData(model: AiModel, messages, systemPrompt: string, temperature: real, tools: list<var>, filePath: string) {
        let baseData = {
            "model": model.model,
            "messages": [
                {role: "system", content: systemPrompt},
                ...messages.map(message => {
                    return {
                        "role": message.role,
                        "content": message.rawContent,
                    }
                }),
            ],
            "stream": true,
            "temperature": temperature,
        };
        if (model.supportsTools && tools.length > 0) {
            baseData["tools"] = tools;
        }
        return model.extraParams ? Object.assign({}, baseData, model.extraParams) : baseData;
    }

    function buildAuthorizationHeader(apiKeyEnvVarName: string): string {
        return `-H "Authorization: Bearer \$\{${apiKeyEnvVarName}\}"`;
    }

    function parseResponseLine(line, message) {
        // Remove 'data: ' prefix if present and trim whitespace
        let cleanData = line.trim();
        const isSse = cleanData.startsWith("data:");
        if (isSse) {
            cleanData = cleanData.slice(5).trim();
        } else if (cleanData.length > 0 && !cleanData.startsWith(":")) {
            // Some providers (e.g. Mistral) return a plain JSON error body on
            // HTTP errors instead of an SSE stream. Buffer it and parse on exit.
            rawErrorBuffer += line + "\n";
            return {};
        }

        // console.log("[AI] OpenAI: Data:", cleanData);
        
        // Handle special cases
        if (!cleanData || cleanData.startsWith(":")) return {};
        if (toolCallEmitted) return {};
        if (cleanData === "[DONE]") {
            return { finished: true };
        }
        
        // Real stuff
        try {
            const dataJson = JSON.parse(cleanData);

            // Error response handling
            if (dataJson.error || dataJson.object === "error") {
                const errorObject = dataJson.error ?? dataJson;
                let detail = errorObject.message || JSON.stringify(errorObject);
                if (errorObject.metadata?.raw) {
                    try {
                        const rawJson = JSON.parse(errorObject.metadata.raw);
                        detail = rawJson.error?.message || errorObject.metadata.raw;
                    } catch (e) {
                        detail = errorObject.metadata.raw;
                    }
                }
                const errorMsg = `**Error**: ${detail}`;
                message.rawContent += errorMsg;
                message.content += errorMsg;
                return { finished: true };
            }

            const choice = dataJson.choices?.[0];

            // Tool / function calls
            const deltaToolCalls = choice?.delta?.tool_calls;
            if (deltaToolCalls && deltaToolCalls.length > 0) {
                for (let i = 0; i < deltaToolCalls.length; i++) {
                    accumulateToolCall(deltaToolCalls[i]);
                }
            }
            const messageToolCalls = dataJson.message?.tool_calls ?? choice?.message?.tool_calls;
            if (messageToolCalls && messageToolCalls.length > 0) {
                for (let i = 0; i < messageToolCalls.length; i++) {
                    accumulateToolCall(messageToolCalls[i]);
                }
            }

            const finishReason = choice?.finish_reason ?? dataJson.finish_reason;
            const hasPendingToolCall = Object.keys(pendingToolCalls).length > 0;
            if (hasPendingToolCall && (finishReason === "tool_calls" || finishReason === "function_call" || finishReason === "stop")) {
                const call = takeFirstToolCall();
                if (call) {
                    toolCallEmitted = true;
                    message.functionName = call.name;
                    message.functionCall = call.name;
                    const marker = `\n\n[[ Function: ${call.name}(${JSON.stringify(call.args, null, 2)}) ]]\n`;
                    message.rawContent += marker;
                    message.content += marker;
                    return { functionCall: call, finished: true };
                }
            }

            let newContent = "";

            const responseContent = choice?.delta?.content || dataJson.message?.content;
            const responseReasoning = choice?.delta?.reasoning || choice?.delta?.reasoning_content;

            if (responseContent && responseContent.length > 0) {
                if (isReasoning) {
                    isReasoning = false;
                    const endBlock = "\n\n</think>\n\n";
                    message.content += endBlock;
                    message.rawContent += endBlock;
                }
                newContent = responseContent;
            } else if (responseReasoning && responseReasoning.length > 0) {
                if (!isReasoning) {
                    isReasoning = true;
                    const startBlock = "\n\n<think>\n\n";
                    message.rawContent += startBlock;
                    message.content += startBlock;
                }
                newContent = responseReasoning;
            }

            message.content += newContent;
            message.rawContent += newContent;

            // Usage metadata
            if (dataJson.usage) {
                return {
                    tokenUsage: {
                        input: dataJson.usage.prompt_tokens ?? -1,
                        output: dataJson.usage.completion_tokens ?? -1,
                        total: dataJson.usage.total_tokens ?? -1
                    }
                };
            }

            if (dataJson.done) {
                return { finished: true };
            }
            
        } catch (e) {
            console.log("[AI] OpenAI: Could not parse line: ", e);
            message.rawContent += line;
            message.content += line;
        }
        
        return {};
    }
    
    function onRequestFinished(message) {
        if (rawErrorBuffer.trim().length > 0) {
            const raw = rawErrorBuffer.trim();
            rawErrorBuffer = "";
            let detail = raw;
            try {
                const json = JSON.parse(raw);
                detail = json.message || json.error?.message || json.detail || raw;
                if (json.error?.metadata?.raw) {
                    try {
                        detail = JSON.parse(json.error.metadata.raw).error?.message || detail;
                    } catch (e) {}
                }
            } catch (e) {}
            const errorMsg = `**Error**: ${detail}`;
            message.rawContent += errorMsg;
            message.content += errorMsg;
            return { finished: true };
        }
        return {};
    }

}
