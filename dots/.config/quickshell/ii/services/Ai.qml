pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common.functions as CF
import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.services.ai

/**
 * Basic service to handle LLM chats. Supports Google's and OpenAI's API formats.
 * Supports Gemini and OpenAI models.
 * Limitations:
 * - For now functions only work with Gemini API format
 */
Singleton {
    id: root

    property Component aiMessageComponent: AiMessageData {}
    property Component aiModelComponent: AiModel {}
    property Component geminiApiStrategy: GeminiApiStrategy {}
    property Component openaiApiStrategy: OpenAiApiStrategy {}
    property Component mistralApiStrategy: MistralApiStrategy {}
    readonly property string interfaceRole: "interface"
    readonly property string apiKeyEnvVarName: "API_KEY"

    signal responseFinished()

    property string systemPrompt: {
        let prompt = Config.options?.ai?.systemPrompt ?? "";
        for (let key in root.promptSubstitutions) {
            // prompt = prompt.replaceAll(key, root.promptSubstitutions[key]);
            // QML/JS doesn't support replaceAll, so use split/join
            prompt = prompt.split(key).join(root.promptSubstitutions[key]);
        }
        return prompt;
    }
    // property var messages: []
    property var messageIDs: []
    property var messageByID: ({})
    readonly property bool generating: requester.running
    readonly property var apiKeys: KeyringStorage.keyringData?.apiKeys ?? {}
    readonly property var apiKeysLoaded: KeyringStorage.loaded
    readonly property bool currentModelHasApiKey: {
        const model = models[currentModelId];
        if (!model || !model.requires_key) return true;
        if (!apiKeysLoaded) return false;
        const key = apiKeys[model.key_id];
        return (key?.length > 0);
    }
    property var postResponseHook
    property real temperature: Persistent.states?.ai?.temperature ?? 0.5
    property QtObject tokenCount: QtObject {
        property int input: -1
        property int output: -1
        property int total: -1
    }

    function idForMessage(message) {
        // Generate a unique ID using timestamp and random value
        return Date.now().toString(36) + Math.random().toString(36).substr(2, 8);
    }

    function safeModelName(modelName) {
        return modelName.replace(/:/g, "_").replace(/ /g, "-").replace(/\//g, "-")
    }

    property list<var> defaultPrompts: []
    property list<var> userPrompts: []
    property list<var> promptFiles: [...defaultPrompts, ...userPrompts]
    property list<var> savedChats: []

    property var promptSubstitutions: {
        "{DISTRO}": SystemInfo.distroName,
        "{DATETIME}": `${DateTime.time}, ${DateTime.collapsedCalendarFormat}`,
        "{WINDOWCLASS}": ToplevelManager.activeToplevel?.appId ?? "Unknown",
        "{DE}": `${SystemInfo.desktopEnvironment} (${SystemInfo.windowingSystem})` 
    }

    // Gemini: https://ai.google.dev/gemini-api/docs/function-calling
    // OpenAI: https://platform.openai.com/docs/guides/function-calling
    property string currentTool: Config?.options.ai.tool ?? "search"
    property var tools: {
        "gemini": {
            "functions": [{"functionDeclarations": [
                {
                    "name": "switch_to_search_mode",
                    "description": "Search the web",
                },
                {
                    "name": "get_shell_config",
                    "description": "Get the desktop shell config file contents",
                },
                {
                    "name": "set_shell_config",
                    "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                    "parameters": {
                        "type": "object",
                        "properties": {
                            "key": {
                                "type": "string",
                                "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                            },
                            "value": {
                                "type": "string",
                                "description": "The value to set, e.g. `true`"
                            }
                        },
                        "required": ["key", "value"]
                    }
                },
                {
                    "name": "run_shell_command",
                    "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                    "parameters": {
                        "type": "object",
                        "properties": {
                            "command": {
                                "type": "string",
                                "description": "The bash command to run",
                            },
                        },
                        "required": ["command"]
                    }
                },
            ]}],
            "search": [{
                "google_search": {}
            }],
            "none": []
        },
        "openai": {
            "functions": [
                {
                    "type": "function",
                    "function": {
                        "name": "get_shell_config",
                        "description": "Get the desktop shell config file contents",
                        "parameters": {}
                    },
                },
                {
                    "type": "function",
                    "function": {
                        "name": "set_shell_config",
                        "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "key": {
                                    "type": "string",
                                    "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                                },
                                "value": {
                                    "type": "string",
                                    "description": "The value to set, e.g. `true`"
                                }
                            },
                            "required": ["key", "value"]
                        }
                    }
                },
                {
                    "type": "function",
                    "function": {
                        "name": "run_shell_command",
                        "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "command": {
                                    "type": "string",
                                    "description": "The bash command to run",
                                },
                            },
                            "required": ["command"]
                        }
                    },
                },
            ],
            "search": [],
            "none": [],
        },
        "mistral": {
            "functions": [
                {
                    "type": "function",
                    "function": {
                        "name": "get_shell_config",
                        "description": "Get the desktop shell config file contents",
                        "parameters": {}
                    },
                },
                {
                    "type": "function",
                    "function": {
                        "name": "set_shell_config",
                        "description": "Set a field in the desktop graphical shell config file. Must only be used after `get_shell_config`.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "key": {
                                    "type": "string",
                                    "description": "The key to set, e.g. `bar.borderless`. MUST NOT BE GUESSED, use `get_shell_config` to see what keys are available before setting.",
                                },
                                "value": {
                                    "type": "string",
                                    "description": "The value to set, e.g. `true`"
                                }
                            },
                            "required": ["key", "value"]
                        }
                    }
                },
                {
                    "type": "function",
                    "function": {
                        "name": "run_shell_command",
                        "description": "Run a shell command in bash and get its output. Use this only for quick commands that don't require user interaction. For commands that require interaction, ask the user to run manually instead.",
                        "parameters": {
                            "type": "object",
                            "properties": {
                                "command": {
                                    "type": "string",
                                    "description": "The bash command to run",
                                },
                            },
                            "required": ["command"]
                        }
                    },
                },
            ],
            "search": [],
            "none": [],
        }
    }
    property list<var> availableTools: Object.keys(root.tools[models[currentModelId]?.api_format] ?? {})
    property var toolDescriptions: {
        "functions": Translation.tr("Commands, edit configs, search.\nTakes an extra turn to switch to search mode if that's needed"),
        "search": Translation.tr("Gives the model search capabilities (immediately)"),
        "none": Translation.tr("Disable tools")
    }

    // Model properties:
    // - name: Name of the model
    // - icon: Icon name of the model
    // - description: Description of the model
    // - endpoint: Endpoint of the model
    // - model: Model name of the model
    // - requires_key: Whether the model requires an API key
    // - key_id: The identifier of the API key. Use the same identifier for models that can be accessed with the same key.
    // - key_get_link: Link to get an API key
    // - key_get_description: Description of pricing and how to get an API key
    // - api_format: The API format of the model. Can be "openai" or "gemini". Default is "openai".
    // - extraParams: Extra parameters to be passed to the model. This is a JSON object.
    property var models: Config.options.policies.ai === 2 ? {} : {
        "gemini-2.5-flash": aiModelComponent.createObject(this, {
            "name": "Gemini 2.5 Flash",
            "icon": "google-gemini-symbolic",
            "description": Translation.tr("Online | Google's model\nNewer model that's slower than its predecessor but should deliver higher quality answers"),
            "homepage": "https://aistudio.google.com",
            "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:streamGenerateContent",
            "model": "gemini-2.5-flash",
            "requires_key": true,
            "key_id": "gemini",
            "key_get_link": "https://aistudio.google.com/app/apikey",
            "key_get_description": Translation.tr("**Pricing**: free. Data used for training.\n\n**Instructions**: Log into Google account, allow AI Studio to create Google Cloud project or whatever it asks, go back and click Get API key"),
            "api_format": "gemini",
        }),
        "gemini-3-flash": aiModelComponent.createObject(this, {
            "name": "Gemini 3 Flash",
            "icon": "google-gemini-symbolic",
            "description": Translation.tr("Online | Google's model\nPro-level intelligence at the speed and pricing of Flash."),
            "homepage": "https://aistudio.google.com",
            "endpoint": "https://generativelanguage.googleapis.com/v1beta/models/gemini-3-flash-preview:streamGenerateContent",
            "model": "gemini-3-flash-preview",
            "requires_key": true,
            "key_id": "gemini",
            "key_get_link": "https://aistudio.google.com/app/apikey",
            "key_get_description": Translation.tr("**Pricing**: free. Data used for training.\n\n**Instructions**: Log into Google account, allow AI Studio to create Google Cloud project or whatever it asks, go back and click Get API key"),
            "api_format": "gemini",
        }),
        "mistral-medium-3": aiModelComponent.createObject(this, {
            "name": "Mistral Medium 3",
            "icon": "mistral-symbolic",
            "description": Translation.tr("Online | %1's model | Delivers fast, responsive and well-formatted answers. Disadvantages: not very eager to do stuff; might make up unknown function calls").arg("Mistral"),
            "homepage": "https://mistral.ai/news/mistral-medium-3",
            "endpoint": "https://api.mistral.ai/v1/chat/completions",
            "model": "mistral-medium-2505",
            "requires_key": true,
            "key_id": "mistral",
            "key_get_link": "https://console.mistral.ai/api-keys",
            "key_get_description": Translation.tr("**Instructions**: Log into Mistral account, go to Keys on the sidebar, click Create new key"),
            "api_format": "mistral",
        }),
        "openrouter-deepseek-r1": aiModelComponent.createObject(this, {
            "name": "DeepSeek R1",
            "icon": "deepseek-symbolic",
            "description": Translation.tr("Online via %1 | %2's model").arg("OpenRouter").arg("DeepSeek"),
            "homepage": "https://openrouter.ai/deepseek/deepseek-r1",
            "endpoint": "https://openrouter.ai/api/v1/chat/completions",
            "model": "deepseek/deepseek-r1",
            "requires_key": true,
            "key_id": "openrouter",
            "key_get_link": "https://openrouter.ai/settings/keys",
            "key_get_description": Translation.tr("**Pricing**: Low/Usage-based. Data use policy varies depending on your OpenRouter account settings.\n\n**Instructions**: Log into OpenRouter account, go to Keys on the topright menu, click Create API Key"),
        }),
        "openrouter-deepseek-free": aiModelComponent.createObject(this, {
            "name": "DeepSeek R1T2 Chimera (Free)",
            "icon": "deepseek-symbolic",
            "description": Translation.tr("Online via %1 | %2's model").arg("OpenRouter").arg("DeepSeek"),
            "homepage": "https://openrouter.ai/tngtech/deepseek-r1t2-chimera:free",
            "endpoint": "https://openrouter.ai/api/v1/chat/completions",
            "model": "tngtech/deepseek-r1t2-chimera:free",
            "requires_key": true,
            "key_id": "openrouter",
            "key_get_link": "https://openrouter.ai/settings/keys",
            "key_get_description": Translation.tr("**Pricing**: free.\n\n**Instructions**: Log into OpenRouter account, go to Keys on the topright menu, click Create API Key"),
            "supportsTools": false,
        }),
        "openrouter-llama-4-maverick-free": aiModelComponent.createObject(this, {
            "name": "Llama 4 Maverick (Free)",
            "icon": "openrouter-symbolic",
            "description": Translation.tr("Online via %1 | %2's model").arg("OpenRouter").arg("Meta"),
            "homepage": "https://openrouter.ai/meta-llama/llama-4-maverick:free",
            "endpoint": "https://openrouter.ai/api/v1/chat/completions",
            "model": "meta-llama/llama-4-maverick:free",
            "requires_key": true,
            "key_id": "openrouter",
            "key_get_link": "https://openrouter.ai/settings/keys",
            "key_get_description": Translation.tr("**Pricing**: free.\n\n**Instructions**: Log into OpenRouter account, go to Keys on the topright menu, click Create API Key"),
        }),
        "openrouter-qwen3-235b-free": aiModelComponent.createObject(this, {
            "name": "Qwen3 235B (Free)",
            "icon": "openrouter-symbolic",
            "description": Translation.tr("Online via %1 | %2's model").arg("OpenRouter").arg("Qwen"),
            "homepage": "https://openrouter.ai/qwen/qwen3-235b-a22b:free",
            "endpoint": "https://openrouter.ai/api/v1/chat/completions",
            "model": "qwen/qwen3-235b-a22b:free",
            "requires_key": true,
            "key_id": "openrouter",
            "key_get_link": "https://openrouter.ai/settings/keys",
            "key_get_description": Translation.tr("**Pricing**: free.\n\n**Instructions**: Log into OpenRouter account, go to Keys on the topright menu, click Create API Key"),
        }),
        "arcee-ai-trinity-large-preview-free": aiModelComponent.createObject(this, {
            "name": "Trinity Large Preview (Free)",
            "icon": "openrouter-symbolic",
            "description": Translation.tr("Online via %1 | %2's model").arg("OpenRouter").arg("Arcee AI"),
            "homepage": "https://openrouter.ai/arcee-ai/trinity-large-preview:free",
            "endpoint": "https://openrouter.ai/api/v1/chat/completions",
            "model": "arcee-ai/trinity-large-preview:free",
            "requires_key": true,
            "key_id": "openrouter",
            "key_get_link": "https://openrouter.ai/settings/keys",
            "key_get_description": Translation.tr("**Pricing**: free.\n\n**Instructions**: Log into OpenRouter account, go to Keys on the topright menu, click Create API Key"),
            "supportsTools": false,
        }),
        "groq-llama-3.3-70b": aiModelComponent.createObject(this, {
            "name": "Llama 3.3 70B (Groq)",
            "icon": "spark-symbolic",
            "description": Translation.tr("Online via %1 | Ultra-fast inference for Llama 3.3 70B").arg("Groq"),
            "homepage": "https://console.groq.com",
            "endpoint": "https://api.groq.com/openai/v1/chat/completions",
            "model": "llama-3.3-70b-versatile",
            "requires_key": true,
            "key_id": "groq",
            "key_get_link": "https://console.groq.com/keys",
            "key_get_description": Translation.tr("**Pricing**: generous free tier.\n\n**Instructions**: Log into Groq Console, go to API Keys, click Create API Key"),
        }),
        "groq-qwen-qwq-32b": aiModelComponent.createObject(this, {
            "name": "Qwen QwQ 32B (Groq)",
            "icon": "spark-symbolic",
            "description": Translation.tr("Online via %1 | Fast reasoning model").arg("Groq"),
            "homepage": "https://console.groq.com",
            "endpoint": "https://api.groq.com/openai/v1/chat/completions",
            "model": "qwen-qwq-32b",
            "requires_key": true,
            "key_id": "groq",
            "key_get_link": "https://console.groq.com/keys",
            "key_get_description": Translation.tr("**Pricing**: generous free tier.\n\n**Instructions**: Log into Groq Console, go to API Keys, click Create API Key"),
        }),
        "cerebras-llama-3.3-70b": aiModelComponent.createObject(this, {
            "name": "Llama 3.3 70B (Cerebras)",
            "icon": "spark-symbolic",
            "description": Translation.tr("Online via %1 | Ultra-fast wafer-scale inference").arg("Cerebras"),
            "homepage": "https://cloud.cerebras.ai",
            "endpoint": "https://api.cerebras.ai/v1/chat/completions",
            "model": "llama-3.3-70b",
            "requires_key": true,
            "key_id": "cerebras",
            "key_get_link": "https://cloud.cerebras.ai/",
            "key_get_description": Translation.tr("**Pricing**: free tier available.\n\n**Instructions**: Log into Cerebras Cloud and generate an API key"),
        }),
        "github-gpt-4o": aiModelComponent.createObject(this, {
            "name": "GPT-4o (GitHub Models)",
            "icon": "github-symbolic",
            "description": Translation.tr("Online via %1 | OpenAI's GPT-4o through GitHub Models").arg("GitHub"),
            "homepage": "https://github.com/marketplace/models",
            "endpoint": "https://models.inference.ai.azure.com/chat/completions",
            "model": "gpt-4o",
            "requires_key": true,
            "key_id": "github",
            "key_get_link": "https://github.com/settings/tokens",
            "key_get_description": Translation.tr("**Pricing**: free rate-limited tier with a GitHub account.\n\n**Instructions**: Create a Personal Access Token (PAT) with `models:read` permission"),
        }),
        "deepseek-chat": aiModelComponent.createObject(this, {
            "name": "DeepSeek Chat (Direct)",
            "icon": "deepseek-symbolic",
            "description": Translation.tr("Online | DeepSeek's direct API"),
            "homepage": "https://platform.deepseek.com",
            "endpoint": "https://api.deepseek.com/chat/completions",
            "model": "deepseek-chat",
            "requires_key": true,
            "key_id": "deepseek",
            "key_get_link": "https://platform.deepseek.com/api_keys",
            "key_get_description": Translation.tr("**Pricing**: Low/Usage-based.\n\n**Instructions**: Log into DeepSeek Platform, go to API keys, click Create new API key"),
        }),
        "deepseek-reasoner": aiModelComponent.createObject(this, {
            "name": "DeepSeek Reasoner (Direct)",
            "icon": "deepseek-symbolic",
            "description": Translation.tr("Online | DeepSeek's reasoning model via direct API"),
            "homepage": "https://platform.deepseek.com",
            "endpoint": "https://api.deepseek.com/chat/completions",
            "model": "deepseek-reasoner",
            "requires_key": true,
            "key_id": "deepseek",
            "key_get_link": "https://platform.deepseek.com/api_keys",
            "key_get_description": Translation.tr("**Pricing**: Low/Usage-based.\n\n**Instructions**: Log into DeepSeek Platform, go to API keys, click Create new API key"),
        }),
        "openai-gpt-4o-mini": aiModelComponent.createObject(this, {
            "name": "GPT-4o mini (OpenAI)",
            "icon": "openai-symbolic",
            "description": Translation.tr("Online | OpenAI's fast, affordable model"),
            "homepage": "https://platform.openai.com",
            "endpoint": "https://api.openai.com/v1/chat/completions",
            "model": "gpt-4o-mini",
            "requires_key": true,
            "key_id": "openai",
            "key_get_link": "https://platform.openai.com/api-keys",
            "key_get_description": Translation.tr("**Pricing**: Usage-based.\n\n**Instructions**: Log into OpenAI Platform, go to API keys, click Create new secret key"),
        }),
    }
    property var modelList: Object.keys(root.models)
    property var currentModelId: (Persistent.states?.ai?.model && (Persistent.states.ai.model in root.models)) ? Persistent.states.ai.model : modelList[0]

    // Provider catalog for interactive onboarding & dynamic model fetching
    readonly property var providerOrder: ["openrouter", "gemini", "groq", "cerebras", "mistral", "deepseek", "openai", "ollama"]
    readonly property var providers: ({
        "openrouter": {
            id: "openrouter",
            name: "OpenRouter",
            icon: "openrouter-symbolic",
            description: Translation.tr("Access many free & paid models with one key"),
            endpoint: "https://openrouter.ai/api/v1/chat/completions",
            modelsEndpoint: "https://openrouter.ai/api/v1/models",
            homepage: "https://openrouter.ai",
            key_id: "openrouter",
            key_get_link: "https://openrouter.ai/settings/keys",
            api_format: "openai",
            requires_key: true
        },
        "gemini": {
            id: "gemini",
            name: "Google Gemini",
            icon: "google-gemini-symbolic",
            description: Translation.tr("Google AI Studio (free tier available)"),
            endpoint: "https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent",
            modelsEndpoint: "https://generativelanguage.googleapis.com/v1beta/models",
            homepage: "https://aistudio.google.com",
            key_id: "gemini",
            key_get_link: "https://aistudio.google.com/app/apikey",
            api_format: "gemini",
            requires_key: true
        },
        "groq": {
            id: "groq",
            name: "Groq",
            icon: "spark-symbolic",
            description: Translation.tr("Ultra-fast Llama, Qwen & reasoning models (free tier)"),
            endpoint: "https://api.groq.com/openai/v1/chat/completions",
            modelsEndpoint: "https://api.groq.com/openai/v1/models",
            homepage: "https://console.groq.com",
            key_id: "groq",
            key_get_link: "https://console.groq.com/keys",
            api_format: "openai",
            requires_key: true
        },
        "cerebras": {
            id: "cerebras",
            name: "Cerebras",
            icon: "spark-symbolic",
            description: Translation.tr("Ultra-fast wafer-scale inference (free tier)"),
            endpoint: "https://api.cerebras.ai/v1/chat/completions",
            modelsEndpoint: "https://api.cerebras.ai/v1/models",
            homepage: "https://cloud.cerebras.ai",
            key_id: "cerebras",
            key_get_link: "https://cloud.cerebras.ai/",
            api_format: "openai",
            requires_key: true
        },
        "mistral": {
            id: "mistral",
            name: "Mistral",
            icon: "mistral-symbolic",
            description: Translation.tr("Mistral AI official API"),
            endpoint: "https://api.mistral.ai/v1/chat/completions",
            modelsEndpoint: "https://api.mistral.ai/v1/models",
            homepage: "https://console.mistral.ai",
            key_id: "mistral",
            key_get_link: "https://console.mistral.ai/api-keys",
            api_format: "mistral",
            requires_key: true
        },
        "deepseek": {
            id: "deepseek",
            name: "DeepSeek",
            icon: "deepseek-symbolic",
            description: Translation.tr("DeepSeek official API"),
            endpoint: "https://api.deepseek.com/chat/completions",
            modelsEndpoint: "https://api.deepseek.com/models",
            homepage: "https://platform.deepseek.com",
            key_id: "deepseek",
            key_get_link: "https://platform.deepseek.com/api_keys",
            api_format: "openai",
            requires_key: true
        },
        "openai": {
            id: "openai",
            name: "OpenAI",
            icon: "openai-symbolic",
            description: Translation.tr("OpenAI official API"),
            endpoint: "https://api.openai.com/v1/chat/completions",
            modelsEndpoint: "https://api.openai.com/v1/models",
            homepage: "https://platform.openai.com",
            key_id: "openai",
            key_get_link: "https://platform.openai.com/api-keys",
            api_format: "openai",
            requires_key: true
        },
        "ollama": {
            id: "ollama",
            name: "Ollama (Local)",
            icon: "ollama-symbolic",
            description: Translation.tr("Local models running on this machine, no API key needed"),
            endpoint: "http://localhost:11434/v1/chat/completions",
            modelsEndpoint: "",
            homepage: "https://ollama.com",
            key_id: "",
            key_get_link: "",
            api_format: "openai",
            requires_key: false
        }
    })

    property string currentProviderId: Persistent.states?.ai?.provider ?? ""
    property bool fetchingProviderModels: false
    property string providerFetchError: ""
    property var fetchedProviderModels: []

    readonly property bool needsSetup: {
        if (!currentProviderId || !(currentProviderId in providers)) return true;
        const p = providers[currentProviderId];
        if (!p.requires_key) return false;
        if (!apiKeysLoaded) return false;
        return !hasApiKeyForProvider(currentProviderId);
    }

    function hasApiKeyForProvider(providerId) {
        const p = providers[providerId];
        if (!p || !p.requires_key) return true;
        const k = apiKeys[p.key_id];
        return !!(k && k.trim().length > 0);
    }

    function setProviderApiKey(providerId, key) {
        const p = providers[providerId];
        if (!p || !p.requires_key) return;
        KeyringStorage.setNestedField(["apiKeys", p.key_id], key.trim());
    }

    function selectProvider(providerId) {
        if (!(providerId in providers)) return;
        Persistent.states.ai.provider = providerId;
        root.currentProviderId = providerId;
        fetchProviderModels(providerId);
    }

    property bool openRouterIsFreeTier: false
    property var modelAccessCache: ({})

    function setModelAccess(modelId, status, message) {
        let next = Object.assign({}, root.modelAccessCache);
        next[modelId] = { status: status, message: message ?? "" };
        root.modelAccessCache = next;
    }

    /**
     * Lightweight health check: sends a 1-token chat request to see whether this
     * model is actually usable with the stored API key.
     * Calls callback(allowed, message).
     */
    function verifyModelAccess(modelId, callback) {
        const model = root.models[modelId];
        if (!model) {
            if (callback) callback(false, Translation.tr("Unknown model"));
            return;
        }

        const cached = root.modelAccessCache[modelId];
        if (cached) {
            if (callback) callback(cached.status !== "denied", cached.message);
            return;
        }

        if (!model.requires_key) {
            root.setModelAccess(modelId, "ok", "");
            if (callback) callback(true, "");
            return;
        }

        const key = (root.apiKeys[model.key_id] ?? "").trim();
        if (key.length === 0) {
            if (callback) callback(false, Translation.tr("No API key set for this provider"));
            return;
        }

        var xhr = new XMLHttpRequest();
        let url = model.endpoint;
        let body = "";
        if (model.api_format === "gemini") {
            const rawModel = (model.model ?? "").replace(/^models\//, "");
            url = `https://generativelanguage.googleapis.com/v1beta/models/${rawModel}:generateContent?key=${encodeURIComponent(key)}`;
            body = JSON.stringify({
                contents: [{ parts: [{ text: "hi" }] }],
                generationConfig: { maxOutputTokens: 1 }
            });
            xhr.open("POST", url, true);
            xhr.setRequestHeader("Content-Type", "application/json");
        } else {
            body = JSON.stringify({
                model: model.model,
                messages: [{ role: "user", content: "hi" }],
                max_tokens: 1,
                stream: false
            });
            xhr.open("POST", url, true);
            xhr.setRequestHeader("Content-Type", "application/json");
            xhr.setRequestHeader("Authorization", `Bearer ${key}`);
        }

        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;

            if (xhr.status >= 200 && xhr.status < 300) {
                root.setModelAccess(modelId, "ok", "");
                if (callback) callback(true, "");
                return;
            }

            let detail = Translation.tr("HTTP %1").arg(xhr.status);
            try {
                const json = JSON.parse(xhr.responseText);
                detail = json.message || json.error?.message || json.detail || detail;
                if (json.error?.metadata?.raw) {
                    try {
                        detail = JSON.parse(json.error.metadata.raw).error?.message || detail;
                    } catch (e) {}
                }
            } catch (e) {}

            // Temporary problems (rate limits, server errors) shouldn't block selection
            const denied = xhr.status === 401 || xhr.status === 402 || xhr.status === 403 || xhr.status === 404;
            root.setModelAccess(modelId, denied ? "denied" : "limited", detail);
            if (callback) callback(!denied, detail);
        };
        xhr.send(body);
    }

    function fetchProviderModels(providerId, onDone) {
        const p = providers[providerId];
        if (!p) return;

        root.providerFetchError = "";

        if (providerId === "ollama") {
            root.fetchingProviderModels = false;
            getOllamaModels.running = true;
            if (onDone) onDone(true, []);
            return;
        }

        const key = (apiKeys[p.key_id] ?? "").trim();
        if (p.requires_key && key.length === 0) {
            root.providerFetchError = Translation.tr("Please enter an API key for %1").arg(p.name);
            if (onDone) onDone(false, []);
            return;
        }

        root.fetchingProviderModels = true;

        if (providerId === "openrouter") {
            var authXhr = new XMLHttpRequest();
            authXhr.open("GET", "https://openrouter.ai/api/v1/auth/key", true);
            authXhr.setRequestHeader("Authorization", `Bearer ${key}`);
            authXhr.onreadystatechange = function() {
                if (authXhr.readyState !== XMLHttpRequest.DONE) return;
                if (authXhr.status === 401 || authXhr.status === 403) {
                    root.fetchingProviderModels = false;
                    root.providerFetchError = Translation.tr("Invalid OpenRouter API key (HTTP %1)").arg(authXhr.status);
                    if (onDone) onDone(false, []);
                    return;
                }
                if (authXhr.status >= 200 && authXhr.status < 300) {
                    try {
                        const authJson = JSON.parse(authXhr.responseText);
                        root.openRouterIsFreeTier = Boolean(authJson.data?.is_free_tier);
                    } catch (e) {
                        root.openRouterIsFreeTier = false;
                    }
                }
                root._fetchProviderModelsList(providerId, p, key, onDone);
            };
            authXhr.send();
        } else {
            root._fetchProviderModelsList(providerId, p, key, onDone);
        }
    }

    function _fetchProviderModelsList(providerId, p, key, onDone) {
        var xhr = new XMLHttpRequest();
        const url = providerId === "gemini"
            ? `${p.modelsEndpoint}?key=${encodeURIComponent(key)}`
            : p.modelsEndpoint;

        xhr.open("GET", url, true);
        if (providerId !== "gemini" && key.length > 0) {
            xhr.setRequestHeader("Authorization", `Bearer ${key}`);
        }
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root.fetchingProviderModels = false;

            if (xhr.status < 200 || xhr.status >= 300) {
                root.providerFetchError = xhr.status === 401 || xhr.status === 403
                    ? Translation.tr("Invalid API key (HTTP %1)").arg(xhr.status)
                    : Translation.tr("Failed to fetch models (HTTP %1)").arg(xhr.status);
                if (onDone) onDone(false, []);
                return;
            }

            try {
                const json = JSON.parse(xhr.responseText);
                let parsed = [];

                if (providerId === "gemini") {
                    const list = json.models ?? [];
                    for (let i = 0; i < list.length; i++) {
                        const item = list[i];
                        const methods = item.supportedGenerationMethods ?? [];
                        if (methods.indexOf("generateContent") === -1) continue;
                        const rawId = (item.name ?? "").replace(/^models\//, "");
                        if (!rawId || rawId.includes("embedding")) continue;
                        parsed.push({
                            key: `gemini-${root.safeModelName(rawId)}`,
                            model: rawId,
                            name: item.displayName || rawId,
                            description: item.description || Translation.tr("Online | Google Gemini model"),
                            endpoint: `https://generativelanguage.googleapis.com/v1beta/models/${rawId}:streamGenerateContent`
                        });
                    }
                } else {
                    const list = json.data ?? [];

                    // Some providers (notably Mistral) list every alias as a
                    // separate model card. Group ids that reference each other
                    // through `aliases` and keep only the first of each family.
                    const seenFamilyIds = new Set();

                    for (let i = 0; i < list.length; i++) {
                        const item = list[i];
                        const rawId = item.id ?? "";
                        if (!rawId) continue;
                        const lower = rawId.toLowerCase();
                        if (lower.includes("embed") || lower.includes("whisper") || lower.includes("tts") || lower.includes("dall-e") || lower.includes("moderation") || lower.includes("audio") || lower.includes("realtime")) {
                            continue;
                        }
                        if (item.archived === true) continue;
                        if (item.capabilities && item.capabilities.completion_chat === false) continue;

                        const aliases = Array.isArray(item.aliases) ? item.aliases : [];
                        const family = [rawId].concat(aliases);
                        let duplicate = false;
                        for (let f = 0; f < family.length; f++) {
                            if (seenFamilyIds.has(family[f])) {
                                duplicate = true;
                                break;
                            }
                        }
                        if (duplicate) continue;
                        for (let f = 0; f < family.length; f++) {
                            seenFamilyIds.add(family[f]);
                        }

                        parsed.push({
                            key: `${providerId}-${root.safeModelName(rawId)}`,
                            model: rawId,
                            name: item.name || rawId,
                            description: Translation.tr("Online via %1 | %2").arg(p.name).arg(rawId),
                            endpoint: p.endpoint,
                            supportsTools: item.capabilities
                                ? item.capabilities.function_calling === true
                                : (Array.isArray(item.supported_parameters)
                                    ? item.supported_parameters.includes("tools")
                                    : true)
                        });
                    }
                    if (providerId === "openrouter") {
                        // Put :free models first so free-tier users see them immediately
                        parsed.sort((a, b) => {
                            const aFree = a.model.endsWith(":free") ? 0 : 1;
                            const bFree = b.model.endsWith(":free") ? 0 : 1;
                            if (aFree !== bFree) return aFree - bFree;
                            return a.name.localeCompare(b.name);
                        });
                    } else {
                        parsed.sort((a, b) => a.name.localeCompare(b.name));
                    }
                }

                if (parsed.length === 0) {
                    root.providerFetchError = Translation.tr("No chat models returned for this API key.");
                    if (onDone) onDone(false, []);
                    return;
                }

                // Replace dynamic models with the active provider's models (+ keep local ollama models)
                let nextModels = {};
                for (let k in root.models) {
                    if (root.models[k] && root.models[k].endpoint === "http://localhost:11434/v1/chat/completions") {
                        nextModels[k] = root.models[k];
                    }
                }
                for (let i = 0; i < parsed.length; i++) {
                    const m = parsed[i];
                    nextModels[m.key] = aiModelComponent.createObject(root, {
                        "name": m.name,
                        "icon": p.icon,
                        "description": m.description,
                        "homepage": p.homepage,
                        "endpoint": m.endpoint,
                        "model": m.model,
                        "requires_key": p.requires_key,
                        "key_id": p.key_id,
                        "key_get_link": p.key_get_link,
                        "api_format": p.api_format,
                        "supportsTools": m.supportsTools ?? true
                    });
                }
                root.models = nextModels;
                root.fetchedProviderModels = parsed;

                // Select first model from this provider if current model isn't available
                if (!(root.currentModelId in root.models) || root.models[root.currentModelId]?.key_id !== p.key_id) {
                    root.setModel(parsed[0].key, false, true);
                }

                if (onDone) onDone(true, parsed);
            } catch (e) {
                root.providerFetchError = Translation.tr("Error parsing model list: %1").arg(e.toString());
                if (onDone) onDone(false, []);
            }
        };
        xhr.send();
    }

    Connections {
        target: KeyringStorage
        function onLoadedChanged() {
            if (!KeyringStorage.loaded) return;
            if (root.currentProviderId && root.hasApiKeyForProvider(root.currentProviderId)) {
                root.fetchProviderModels(root.currentProviderId);
            }
        }
    }

    property var apiStrategies: {
        "openai": openaiApiStrategy.createObject(this),
        "gemini": geminiApiStrategy.createObject(this),
        "mistral": mistralApiStrategy.createObject(this),
    }
    property ApiStrategy currentApiStrategy: apiStrategies[models[currentModelId]?.api_format || "openai"]

    function addUserModels() {
        (Config?.options.ai?.extraModels ?? []).forEach(model => {
            const safeModelName = root.safeModelName(model["model"]);
            root.addModel(safeModelName, model)
        });
    }

    Connections {
        target: Config
        function onReadyChanged() {
            if (!Config.ready) return;
            root.addUserModels()
        }
    }

    property string requestScriptFilePath: `${Directories.runtimeTmp}/ai/request.sh`
    property string pendingFilePath: ""

    /* Lightweight one-shot completions (e.g. wallpaper quotes).
       Uses its own strategy instances and never touches messageIDs, so it cannot
       pollute or disturb an ongoing chat. */
    property string oneShotScriptFilePath: `${Directories.state}/user/ai/oneshot.sh`
    property var oneShotStrategies: {
        "openai": openaiApiStrategy.createObject(this),
        "gemini": geminiApiStrategy.createObject(this),
        "mistral": mistralApiStrategy.createObject(this),
    }

    function generateOneShot(prompt, systemPromptOverride, callback) {
        const model = models[currentModelId];
        if (!model) { if (callback) callback(""); return; }
        if (model.requires_key && !KeyringStorage.loaded) KeyringStorage.fetchKeyringData();
        if (model.requires_key && !currentModelHasApiKey) { if (callback) callback(""); return; }

        const strategy = oneShotStrategies[model.api_format || "openai"];
        strategy.reset();
        if (model.requires_key)
            oneShotRequester.environment[`${apiKeyEnvVarName}`] = root.apiKeys ? (root.apiKeys[model.key_id] ?? "") : "";

        const endpoint = strategy.buildEndpoint(model);
        const messages = [{ role: "user", rawContent: prompt }];
        // Empty tools list and no attached file: this is a plain text completion.
        const data = strategy.buildRequestData(model, messages, systemPromptOverride ?? "", 0.9, [], "");

        oneShotRequester.currentStrategy = strategy;
        oneShotRequester.onDone = callback;
        oneShotRequester.message = aiMessageComponent.createObject(root, {
            "role": "assistant",
            "model": currentModelId,
            "content": "",
            "rawContent": "",
            "thinking": false,
            "done": false,
        });

        const headerString = "-H 'Content-Type: application/json'";
        const authHeader = strategy.buildAuthorizationHeader(apiKeyEnvVarName);
        let scriptContent = "#!/usr/bin/env bash\n";
        scriptContent += `curl --no-buffer --connect-timeout 10 --max-time 60 "${endpoint}" ${headerString}`
            + (authHeader ? ` ${authHeader}` : "")
            + ` --data '${CF.StringUtils.shellSingleQuoteEscape(JSON.stringify(data))}'`
            + "\n";
        scriptContent = strategy.finalizeScriptContent(scriptContent);

        const shellScriptPath = CF.FileUtils.trimFileProtocol(oneShotScriptFilePath);
        oneShotScriptFile.path = Qt.resolvedUrl(shellScriptPath);
        oneShotScriptFile.setText(scriptContent);
        oneShotRequester.command = ["bash", shellScriptPath];
        oneShotRequester.running = true;
    }

    Component.onCompleted: {
        setModel(currentModelId, false, false); // Do necessary setup for model
        root.addUserModels() // Config onReadyChanged above might not fire if config is loaded before this service
    }

    function guessModelLogo(model) {
        if (model.includes("llama")) return "ollama-symbolic";
        if (model.includes("gemma")) return "google-gemini-symbolic";
        if (model.includes("deepseek")) return "deepseek-symbolic";
        if (/^phi\d*:/i.test(model)) return "microsoft-symbolic";
        return "ollama-symbolic";
    }

    function guessModelName(model) {
        const replaced = model.replace(/-/g, ' ').replace(/:/g, ' ');
        let words = replaced.split(' ');
        words[words.length - 1] = words[words.length - 1].replace(/(\d+)b$/, (_, num) => `${num}B`)
        words = words.map((word) => {
            return (word.charAt(0).toUpperCase() + word.slice(1))
        });
        if (words[words.length - 1] === "Latest") words.pop();
        else words[words.length - 1] = `(${words[words.length - 1]})`; // Surround the last word with square brackets
        const result = words.join(' ');
        return result;
    }

    function addModel(modelName, data) {
        root.models = Object.assign({}, root.models, {
            [modelName]: aiModelComponent.createObject(this, data)
        });
    }

    Process {
        id: getOllamaModels
        running: true
        command: ["bash", "-c", `${Directories.scriptPath}/ai/show-installed-ollama-models.sh`.replace(/file:\/\//, "")]
        stdout: SplitParser {
            onRead: data => {
                try {
                    if (data.length === 0) return;
                    const dataJson = JSON.parse(data);
                    // root.modelList = [...root.modelList, ...dataJson]; // Don't need this if addModel updates it
                    dataJson.forEach(model => {
                        const safeModelName = root.safeModelName(model);
                        root.addModel(safeModelName, {
                            "name": guessModelName(model),
                            "icon": guessModelLogo(model),
                            "description": Translation.tr("Local Ollama model | %1").arg(model),
                            "homepage": `https://ollama.com/library/${model}`,
                            "endpoint": "http://localhost:11434/v1/chat/completions",
                            "model": model,
                            "requires_key": false,
                        })
                    });
                } catch (e) {
                    console.log("Could not fetch Ollama models:", e);
                }
            }
        }
    }

    Process {
        id: getDefaultPrompts
        running: true
        command: ["ls", "-1", Directories.defaultAiPrompts]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                root.defaultPrompts = text.split("\n")
                    .filter(fileName => fileName.endsWith(".md") || fileName.endsWith(".txt"))
                    .map(fileName => `${Directories.defaultAiPrompts}/${fileName}`)
            }
        }
    }

    Process {
        id: getUserPrompts
        running: true
        command: ["ls", "-1", Directories.userAiPrompts]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                root.userPrompts = text.split("\n")
                    .filter(fileName => fileName.endsWith(".md") || fileName.endsWith(".txt"))
                    .map(fileName => `${Directories.userAiPrompts}/${fileName}`)
            }
        }
    }

    Process {
        id: getSavedChats
        running: true
        command: ["ls", "-1", Directories.aiChats]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.length === 0) return;
                root.savedChats = text.split("\n")
                    .filter(fileName => fileName.endsWith(".json"))
                    .map(fileName => `${Directories.aiChats}/${fileName}`)
            }
        }
    }

    FileView {
        id: promptLoader
        watchChanges: false;
        onLoadedChanged: {
            if (!promptLoader.loaded) return;
            Config.options.ai.systemPrompt = promptLoader.text();
            root.addMessage(Translation.tr("Loaded the following system prompt\n\n---\n\n%1").arg(Config.options.ai.systemPrompt), root.interfaceRole);
        }
    }

    function printPrompt() {
        root.addMessage(Translation.tr("The current system prompt is\n\n---\n\n%1").arg(Config.options.ai.systemPrompt), root.interfaceRole);
    }

    function loadPrompt(filePath) {
        promptLoader.path = "" // Unload
        promptLoader.path = filePath; // Load
        promptLoader.reload();
    }

    function addMessage(message, role) {
        if (message.length === 0) return;
        const aiMessage = aiMessageComponent.createObject(root, {
            "role": role,
            "content": message,
            "rawContent": message,
            "thinking": false,
            "done": true,
        });
        const id = idForMessage(aiMessage);
        root.messageIDs = [...root.messageIDs, id];
        root.messageByID[id] = aiMessage;
    }

    function removeMessage(index) {
        if (index < 0 || index >= messageIDs.length) return;
        const id = root.messageIDs[index];
        root.messageIDs.splice(index, 1);
        root.messageIDs = [...root.messageIDs];
        delete root.messageByID[id];
    }

    function addApiKeyAdvice(model) {
        root.addMessage(
            Translation.tr('To set an API key, pass it with the %4 command\n\nTo view the key, pass "get" with the command<br/>\n\n### For %1:\n\n**Link**: %2\n\n%3')
                .arg(model.name).arg(model.key_get_link).arg(model.key_get_description ?? Translation.tr("<i>No further instruction provided</i>")).arg("/key"), 
            Ai.interfaceRole
        );
    }

    function getModel() {
        return models[currentModelId] ?? models[modelList[0]];
    }

    function setModel(modelId, feedback = true, setPersistentState = true) {
        if (!modelId) modelId = ""
        modelId = modelId.toLowerCase()
        if (modelList.indexOf(modelId) !== -1) {
            const model = models[modelId]
            // See if policy prevents online models
            if (Config.options.policies.ai === 2 && !model.endpoint.includes("localhost")) {
                root.addMessage(
                    Translation.tr("Online models disallowed\n\nControlled by `policies.ai` config option"),
                    root.interfaceRole
                );
                return;
            }
            if (setPersistentState) Persistent.states.ai.model = modelId;
            if (feedback) root.addMessage(Translation.tr("Model set to %1").arg(model.name), root.interfaceRole);
            if (model.requires_key) {
                // If key not there show advice
                if (root.apiKeysLoaded && (!root.apiKeys[model.key_id] || root.apiKeys[model.key_id].length === 0)) {
                    root.addApiKeyAdvice(model)
                }
            }
        } else {
            if (modelList.length === 0) {
                 root.addMessage(Translation.tr("No models available. This likely means 'policies.ai' is set to 2 (Local Only) in your config, but no local models (Ollama) were found."), Ai.interfaceRole);
            } else {
                if (feedback) root.addMessage(Translation.tr("Invalid model. Supported: \n```\n") + modelList.join("\n") + "\n```", Ai.interfaceRole);
            }
        }
    }

    function setTool(tool) {
        if (!root.tools[models[currentModelId]?.api_format] || !(tool in root.tools[models[currentModelId]?.api_format])) {
            root.addMessage(Translation.tr("Invalid tool. Supported tools:\n- %1").arg(root.availableTools.join("\n- ")), root.interfaceRole);
            return false;
        }
        Config.options.ai.tool = tool;
        return true;
    }
    
    function getTemperature() {
        return root.temperature;
    }

    function setTemperature(value) {
        if (value == NaN || value < 0 || value > 2) {
            root.addMessage(Translation.tr("Temperature must be between 0 and 2"), Ai.interfaceRole);
            return;
        }
        Persistent.states.ai.temperature = value;
        root.temperature = value;
        root.addMessage(Translation.tr("Temperature set to %1").arg(value), Ai.interfaceRole);
    }

    function setApiKey(key) {
        const model = models[currentModelId];
        if (!model) {
            root.addMessage(Translation.tr("No valid model selected. Please select a model first."), Ai.interfaceRole);
            return;
        }
        if (!model.requires_key) {
            root.addMessage(Translation.tr("%1 does not require an API key").arg(model.name), Ai.interfaceRole);
            return;
        }
        if (!key || key.length === 0) {
            const model = models[currentModelId];
            root.addApiKeyAdvice(model)
            return;
        }
        KeyringStorage.setNestedField(["apiKeys", model.key_id], key.trim());
        root.addMessage(Translation.tr("API key set for %1").arg(model.name), Ai.interfaceRole);
    }

    function printApiKey() {
        const model = models[currentModelId];
        if (model.requires_key) {
            const key = root.apiKeys[model.key_id];
            if (key) {
                root.addMessage(Translation.tr("API key:\n\n```txt\n%1\n```").arg(key), Ai.interfaceRole);
            } else {
                root.addMessage(Translation.tr("No API key set for %1").arg(model.name), Ai.interfaceRole);
            }
        } else {
            root.addMessage(Translation.tr("%1 does not require an API key").arg(model.name), Ai.interfaceRole);
        }
    }

    function printTemperature() {
        root.addMessage(Translation.tr("Temperature: %1").arg(root.temperature), Ai.interfaceRole);
    }

    function clearMessages() {
        root.messageIDs = [];
        root.messageByID = ({});
        root.tokenCount.input = -1;
        root.tokenCount.output = -1;
        root.tokenCount.total = -1;
    }

    FileView {
        id: requesterScriptFile
    }

    Process {
        id: requester
        property list<string> baseCommand: ["bash"]
        property AiMessageData message
        property ApiStrategy currentStrategy

        function markDone() {
            requester.message.done = true;
            if (requester.message.thinking) requester.message.thinking = false;
            if (root.postResponseHook) {
                root.postResponseHook();
                root.postResponseHook = null; // Reset hook after use
            }
            root.saveChat("lastSession")
            root.responseFinished()
        }

        function makeRequest() {
            const model = models[currentModelId];

            // Fetch API keys if needed
            if (model?.requires_key && !KeyringStorage.loaded) KeyringStorage.fetchKeyringData();
            
            requester.currentStrategy = root.currentApiStrategy;
            requester.currentStrategy.reset(); // Reset strategy state

            /* Put API key in environment variable */
            if (model.requires_key) requester.environment[`${root.apiKeyEnvVarName}`] = root.apiKeys ? (root.apiKeys[model.key_id] ?? "") : ""

            /* Build endpoint, request data */
            const endpoint = root.currentApiStrategy.buildEndpoint(model);
            const messageArray = root.messageIDs.map(id => root.messageByID[id]);
            const filteredMessageArray = messageArray.filter(message => message.role !== Ai.interfaceRole);
            const data = root.currentApiStrategy.buildRequestData(model, filteredMessageArray, root.systemPrompt, root.temperature, root.tools[model.api_format][root.currentTool], root.pendingFilePath);
            // console.log("[Ai] Request data: ", JSON.stringify(data, null, 2));

            let requestHeaders = {
                "Content-Type": "application/json",
            }
            
            /* Create local message object */
            requester.message = root.aiMessageComponent.createObject(root, {
                "role": "assistant",
                "model": currentModelId,
                "content": "",
                "rawContent": "",
                "thinking": true,
                "done": false,
            });
            const id = idForMessage(requester.message);
            root.messageIDs = [...root.messageIDs, id];
            root.messageByID[id] = requester.message;

            /* Build header string for curl */ 
            let headerString = Object.entries(requestHeaders)
                .filter(([k, v]) => v && v.length > 0)
                .map(([k, v]) => `-H '${k}: ${v}'`)
                .join(' ');

            // console.log("Request headers: ", JSON.stringify(requestHeaders));
            // console.log("Header string: ", headerString);

            /* Get authorization header from strategy */
            const authHeader = requester.currentStrategy.buildAuthorizationHeader(root.apiKeyEnvVarName);
            
            /* Script shebang */
            const scriptShebang = "#!/usr/bin/env bash\n";

            /* Create extra setup when there's an attached file */
            let scriptFileSetupContent = ""
            if (root.pendingFilePath && root.pendingFilePath.length > 0) {
                requester.message.localFilePath = root.pendingFilePath;
                scriptFileSetupContent = requester.currentStrategy.buildScriptFileSetup(root.pendingFilePath);
                root.pendingFilePath = ""
            }

            /* Create command string */
            let scriptRequestContent = ""
            scriptRequestContent += `curl --no-buffer --connect-timeout 10 --max-time 120 "${endpoint}"`
                + ` ${headerString}`
                + (authHeader ? ` ${authHeader}` : "")
                + ` --data '${CF.StringUtils.shellSingleQuoteEscape(JSON.stringify(data))}'`
                + "\n"
            
            /* Send the request */
            const scriptContent = requester.currentStrategy.finalizeScriptContent(scriptShebang + scriptFileSetupContent + scriptRequestContent)
            const shellScriptPath = CF.FileUtils.trimFileProtocol(root.requestScriptFilePath)
            requesterScriptFile.path = Qt.resolvedUrl(shellScriptPath)
            requesterScriptFile.setText(scriptContent)
            requester.command = baseCommand.concat([shellScriptPath]);
            requester.running = true
        }

        stdout: SplitParser {
            onRead: data => {
                if (data.length === 0) return;
                if (requester.message.thinking) requester.message.thinking = false;
                // console.log("[Ai] Raw response line: ", data);

                // Handle response line
                try {
                    const result = requester.currentStrategy.parseResponseLine(data, requester.message);
                    // console.log("[Ai] Parsed response result: ", JSON.stringify(result, null, 2));

                    if (result.functionCall) {
                        requester.message.functionCall = result.functionCall;
                        root.handleFunctionCall(result.functionCall.name, result.functionCall.args, requester.message);
                    }
                    if (result.tokenUsage) {
                        root.tokenCount.input = result.tokenUsage.input;
                        root.tokenCount.output = result.tokenUsage.output;
                        root.tokenCount.total = result.tokenUsage.total;
                    }
                    if (result.finished) {
                        requester.markDone();
                    }
                    
                } catch (e) {
                    console.log("[AI] Could not parse response: ", e);
                    requester.message.rawContent += data;
                    requester.message.content += data;
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            const result = requester.currentStrategy.onRequestFinished(requester.message);
            
            if (result.finished) {
                requester.markDone();
            } else if (!requester.message.done) {
                requester.markDone();
            }

            // Remember models that are not usable with this key so the picker can hide them
            const responseContent = requester.message.content ?? "";
            if (responseContent.includes("**Error**")) {
                const lower = responseContent.toLowerCase();
                const deniedKeywords = ["billing", "subscription", "insufficient", "credits", "payment", "no access", "does not exist", "not found", "not available"];
                if (deniedKeywords.some(keyword => lower.includes(keyword))) {
                    root.setModelAccess(requester.message.model, "denied", responseContent.replace("**Error**:", "").trim());
                }
            }

            // Handle error responses
            if (requester.message.content.includes("API key not valid")) {
                root.addApiKeyAdvice(models[requester.message.model]);
            }
        }
    }

    FileView {
        id: oneShotScriptFile
    }

    Process {
        id: oneShotRequester
        property AiMessageData message
        property ApiStrategy currentStrategy
        property var onDone: null

        stdout: SplitParser {
            onRead: data => {
                if (data.length === 0) return;
                try {
                    oneShotRequester.currentStrategy.parseResponseLine(data, oneShotRequester.message);
                } catch (e) {
                    oneShotRequester.message.content += data;
                }
            }
        }

        onExited: (exitCode, exitStatus) => {
            try {
                oneShotRequester.currentStrategy.onRequestFinished(oneShotRequester.message);
            } catch (e) {}
            const text = (oneShotRequester.message?.content ?? "").trim();
            const cb = oneShotRequester.onDone;
            oneShotRequester.onDone = null;
            if (cb) cb(text);
        }
    }

    function sendUserMessage(message) {
        if (message.length === 0) return;
        root.addMessage(message, "user");
        requester.makeRequest();
    }

    function attachFile(filePath: string) {
        root.pendingFilePath = CF.FileUtils.trimFileProtocol(filePath);
    }

    function regenerate(messageIndex) {
        if (messageIndex < 0 || messageIndex >= messageIDs.length) return;
        const id = root.messageIDs[messageIndex];
        const message = root.messageByID[id];
        if (message.role !== "assistant") return;
        // Remove all messages after this one
        for (let i = root.messageIDs.length - 1; i >= messageIndex; i--) {
            root.removeMessage(i);
        }
        requester.makeRequest();
    }

    function createFunctionOutputMessage(name, output, includeOutputInChat = true) {
        return aiMessageComponent.createObject(root, {
            "role": "user",
            "content": `[[ Output of ${name} ]]${includeOutputInChat ? ("\n\n<think>\n" + output + "\n</think>") : ""}`,
            "rawContent": `[[ Output of ${name} ]]${includeOutputInChat ? ("\n\n<think>\n" + output + "\n</think>") : ""}`,
            "functionName": name,
            "functionResponse": output,
            "thinking": false,
            "done": true,
            // "visibleToUser": false,
        });
    }

    function addFunctionOutputMessage(name, output) {
        const aiMessage = createFunctionOutputMessage(name, output);
        const id = idForMessage(aiMessage);
        root.messageIDs = [...root.messageIDs, id];
        root.messageByID[id] = aiMessage;
    }

    function rejectCommand(message: AiMessageData) {
        if (!message.functionPending) return;
        message.functionPending = false; // User decided, no more "thinking"
        addFunctionOutputMessage(message.functionName, Translation.tr("Command rejected by user"))
        Qt.callLater(() => requester.makeRequest());
    }

    function approveCommand(message: AiMessageData) {
        if (!message.functionPending) return;
        message.functionPending = false; // User decided, no more "thinking"

        const responseMessage = createFunctionOutputMessage(message.functionName, "", false);
        const id = idForMessage(responseMessage);
        root.messageIDs = [...root.messageIDs, id];
        root.messageByID[id] = responseMessage;

        commandExecutionProc.message = responseMessage;
        commandExecutionProc.baseMessageContent = responseMessage.content;
        commandExecutionProc.shellCommand = message.functionCall.args.command;
        commandExecutionProc.running = true; // Start the command execution
    }

    Process {
        id: commandExecutionProc
        property string shellCommand: ""
        property AiMessageData message
        property string baseMessageContent: ""
        command: ["bash", "-c", shellCommand]
        stdout: SplitParser {
            onRead: (output) => {
                commandExecutionProc.message.functionResponse += output + "\n\n";
                const updatedContent = commandExecutionProc.baseMessageContent + `\n\n<think>\n<tt>${commandExecutionProc.message.functionResponse}</tt>\n</think>`;
                commandExecutionProc.message.rawContent = updatedContent;
                commandExecutionProc.message.content = updatedContent;
            }
        }
        onExited: (exitCode, exitStatus) => {
            commandExecutionProc.message.functionResponse += `[[ Command exited with code ${exitCode} (${exitStatus}) ]]\n`;
            requester.makeRequest(); // Continue
        }
    }

    function handleFunctionCall(name, args: var, message: AiMessageData) {
        if (name === "switch_to_search_mode") {
            const modelId = root.currentModelId;
            root.currentTool = "search"
            root.postResponseHook = () => { root.currentTool = "functions" }
            addFunctionOutputMessage(name, Translation.tr("Switched to search mode. Continue with the user's request."))
            Qt.callLater(() => requester.makeRequest());
        } else if (name === "get_shell_config") {
            const configJson = CF.ObjectUtils.toPlainObject(Config.options)
            addFunctionOutputMessage(name, JSON.stringify(configJson));
            Qt.callLater(() => requester.makeRequest());
        } else if (name === "set_shell_config") {
            if (!args.key || !args.value) {
                addFunctionOutputMessage(name, Translation.tr("Invalid arguments. Must provide `key` and `value`."));
                Qt.callLater(() => requester.makeRequest());
                return;
            }
            const key = args.key;
            const value = args.value;
            Config.setNestedValue(key, value);
            addFunctionOutputMessage(name, Translation.tr("Set %1 to %2").arg(key).arg(value));
            Qt.callLater(() => requester.makeRequest());
        } else if (name === "run_shell_command") {
            if (!args.command || args.command.length === 0) {
                addFunctionOutputMessage(name, Translation.tr("Invalid arguments. Must provide `command`."));
                Qt.callLater(() => requester.makeRequest());
                return;
            }
            const contentToAppend = `\n\n**Command execution request**\n\n\`\`\`command\n${args.command}\n\`\`\``;
            message.rawContent += contentToAppend;
            message.content += contentToAppend;
            message.functionPending = true; // Use thinking to indicate the command is waiting for approval
        }
        else root.addMessage(Translation.tr("Unknown function call: %1").arg(name), "assistant");
    }

    function chatToJson() {
        return root.messageIDs.map(id => {
            const message = root.messageByID[id]
            return ({
                "role": message.role,
                "rawContent": message.rawContent,
                "fileMimeType": message.fileMimeType,
                "fileUri": message.fileUri,
                "localFilePath": message.localFilePath,
                "model": message.model,
                "thinking": false,
                "done": true,
                "annotations": message.annotations,
                "annotationSources": message.annotationSources,
                "functionName": message.functionName,
                "functionCall": message.functionCall,
                "functionResponse": message.functionResponse,
                "visibleToUser": message.visibleToUser,
            })
        })
    }

    FileView {
        id: chatSaveFile
        property string chatName: ""
        path: chatName.length > 0 ? `${Directories.aiChats}/${chatName}.json` : ""
        blockLoading: true // Prevent race conditions
    }

    /**
     * Saves chat to a JSON list of message objects.
     * @param chatName name of the chat
     */
    function saveChat(chatName) {
        chatSaveFile.chatName = chatName.trim()
        const saveContent = JSON.stringify(root.chatToJson())
        chatSaveFile.setText(saveContent)
        getSavedChats.running = true;
    }

    /**
     * Loads chat from a JSON list of message objects.
     * @param chatName name of the chat
     */
    function loadChat(chatName) {
        try {
            chatSaveFile.chatName = chatName.trim()
            chatSaveFile.reload()
            const saveContent = chatSaveFile.text()
            // console.log(saveContent)
            const saveData = JSON.parse(saveContent)
            root.clearMessages()
            root.messageIDs = saveData.map((_, i) => {
                return i
            })
            // console.log(JSON.stringify(messageIDs))
            for (let i = 0; i < saveData.length; i++) {
                const message = saveData[i];
                root.messageByID[i] = root.aiMessageComponent.createObject(root, {
                    "role": message.role,
                    "rawContent": message.rawContent,
                    "content": message.rawContent,
                    "fileMimeType": message.fileMimeType,
                    "fileUri": message.fileUri,
                    "localFilePath": message.localFilePath,
                    "model": message.model,
                    "thinking": message.thinking,
                    "done": message.done,
                    "annotations": message.annotations,
                    "annotationSources": message.annotationSources,
                    "functionName": message.functionName,
                    "functionCall": message.functionCall,
                    "functionResponse": message.functionResponse,
                    "visibleToUser": message.visibleToUser,
                });
            }
        } catch (e) {
            console.log("[AI] Could not load chat: ", e);
        } finally {
            getSavedChats.running = true;
        }
    }
}
