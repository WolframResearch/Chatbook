(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Settings`" ];
Begin[ "`Private`" ];

(* :!CodeAnalysis::BeginBlock:: *)

Needs[ "Wolfram`Chatbook`"                   ];
Needs[ "Wolfram`Chatbook`Actions`"           ];
Needs[ "Wolfram`Chatbook`Common`"            ];
Needs[ "Wolfram`Chatbook`Personas`"          ];
Needs[ "Wolfram`Chatbook`ResourceInstaller`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$cloudInheritanceFix := $cloudNotebooks;

$defaultChatSettings = <|
    "AllowSelectionContext"          -> Automatic,
    "AppendCitations"                -> Automatic,
    "AppName"                        -> Automatic,
    "Assistance"                     -> Automatic,
    "Authentication"                 -> Automatic,
    "AutoFormat"                     -> True,
    "AutoSaveConversations"          -> Automatic,
    "BasePrompt"                     -> Automatic,
    "BypassResponseChecking"         -> Automatic,
    "ChatContextPreprompt"           -> Automatic,
    "ChatDrivenNotebook"             -> False,
    "ChatHistoryLength"              -> 1000,
    "ChatInputIndicator"             -> Automatic,
    "ConversationUUID"               -> None,
    "ConversionRules"                -> None,
    "ConvertSystemRoleToUser"        -> Automatic,
    "DiscourageExtraToolCalls"       -> Automatic,
    "DynamicAutoFormat"              -> Automatic,
    "EnableChatGroupSettings"        -> False,
    "EnabledBasePrompts"             -> Automatic,
    "EnableLLMServices"              -> Automatic,
    "EndToken"                       -> Automatic,
    "ExcludedBasePrompts"            -> Automatic,
    "ExperimentalFeatures"           -> Automatic,
    "ForceSynchronous"               -> Automatic,
    "FrequencyPenalty"               -> 0.1,
    "HandlerFunctions"               :> $DefaultChatHandlerFunctions,
    "HandlerFunctionsKeys"           -> Automatic,
    "HybridToolMethod"               -> Automatic,
    "IncludeHistory"                 -> Automatic,
    "InitialChatCell"                -> True,
    "LLMEvaluator"                   -> "WolframAIAssistant",
    "MaxCellStringLength"            -> Automatic,
    "MaxContextTokens"               -> Automatic,
    "MaxOutputCellStringLength"      -> Automatic,
    "MaxTokens"                      -> Automatic,
    "MaxToolResponses"               -> Automatic,
    "MergeMessages"                  -> True,
    "MinimumResponsesToSave"         -> 1,
    "Model"                          :> $DefaultModel,
    "Multimodal"                     -> Automatic,
    "NotebookWriteMethod"            -> Automatic,
    "OpenAIAPICompletionURL"         -> "https://api.openai.com/v1/chat/completions",
    "OpenAIKey"                      -> Automatic,
    "OpenToolCallBoxes"              -> Automatic,
    "PersonaFavorites"               -> $corePersonaNames,
    "PresencePenalty"                -> Automatic,
    "ProcessingFunctions"            :> $DefaultChatProcessingFunctions,
    "PromptCacheOptimization"        -> Automatic,
    "PromptGeneratorMessagePosition" -> 2,
    "PromptGeneratorMessageRole"     -> "System",
    "PromptGenerators"               -> Automatic,
    "PromptGeneratorsEnabled"        -> Automatic, (* TODO *)
    "Prompts"                        -> { },
    "ProviderPreferences"            -> Automatic,
    "Reasoning"                      -> Automatic,
    "RefusalFallbackModel"           -> Automatic,
    "ReplaceUnicodeCharacters"       -> Automatic,
    "RequestMethod"                  -> Automatic,
    "SendToolResponse"               -> Automatic,
    "SetCellDingbat"                 -> True,
    "ShowMinimized"                  -> Automatic,
    "ShowProgressText"               -> Automatic,
    "Skills"                         -> Automatic,
    "SplitToolResponseMessages"      -> Automatic,
    "StopTokens"                     -> Automatic,
    "StreamingOutputMethod"          -> Automatic,
    "TabbedOutput"                   -> Automatic, (* TODO: define a "MaxOutputPages" setting *) (* Cloud is False *)
    "TargetCloudObject"              -> Automatic,
    "Temperature"                    -> Automatic,
    "TimeConstraint"                 -> Automatic,
    "TokenBudgetMultiplier"          -> Automatic,
    "Tokenizer"                      -> Automatic,
    "ToolCallExamplePromptStyle"     -> Automatic,
    "ToolCallFrequency"              -> Automatic,
    "ToolCallLabels"                 -> Automatic,
    "ToolCallRetryMessage"           -> Automatic,
    "ToolExamplePrompt"              -> Automatic,
    "ToolMethod"                     -> Automatic,
    "ToolOptions"                    :> $DefaultToolOptions,
    "ToolResponseRole"               -> Automatic,
    "ToolResponseStyle"              -> Automatic,
    "Tools"                          -> Automatic,
    "ToolSelectionType"              -> <| |>,
    "ToolsEnabled"                   -> Automatic,
    "TopP"                           -> 1,
    "TrackScrollingWhenPlaced"       -> Automatic,
    "UserInstructions"               -> Automatic,
    "VisiblePersonas"                -> $corePersonaNames
|>;

$cachedGlobalSettings := $cachedGlobalSettings = getGlobalSettingsFile[ ];

$nonInheritedPersonaValues = {
    "ChatDrivenNotebook",
    "CurrentPreferencesTab",
    "EnableLLMServices",
    "Icon",
    "InheritanceTest",
    "InitialChatCell",
    "LLMEvaluator",
    "PersonaFavorites",
    "ServiceDefaultModel"
};

$currentChatSettings          = None;
$currentSettingsCache         = None;
$absoluteCurrentSettingsCache = None;


$experimentalFeatures = { };


$modelInheritedLists = {
    "BasePrompt",
    "ExcludedBasePrompts"
};

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Argument Patterns*)
$$validRootSettingValue = Inherited | _? (AssociationQ@*Association);
$$frontEndObject        = HoldPattern[ $FrontEnd | _FrontEndObject ];
$$hybridToolService     = "OpenAI"|"AzureOpenAI"|"LLMKit";
$$hybridToolModel       = _String | { $$hybridToolService, _ } | KeyValuePattern[ "Service" -> $$hybridToolService ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Model-specific settings*)
$modelAutoSettings = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Services*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Anthropic*)
$modelAutoSettings[ "Anthropic" ] = <| |>;

$modelAutoSettings[ "Anthropic", Automatic ] = <|
    "PresencePenalty"           -> Missing[ "NotSupported" ],
    (* LLMConnections moves all system messages into the system prompt, so turn messages would collect there: *)
    "PromptCacheOptimization"   -> False,
    "ReplaceUnicodeCharacters"  -> True,
    "SplitToolResponseMessages" -> True, (* Temporary workaround for bug 458548 *)
    "ToolMethod"                -> "Service"
|>;

$modelAutoSettings[ "Anthropic", "Claude2" ] = <|
    "ToolMethod"       -> Verbatim @ Automatic,
    "ToolResponseRole" -> "User"
|>;

$modelAutoSettings[ "Anthropic", "Claude3" ] = <|
    "MaxContextTokens"  -> 200000,
    "ToolExamplePrompt" -> None
|>;

$modelAutoSettings[ "Anthropic", "Claude37Sonnet" ] = <|
    "DiscourageExtraToolCalls" -> True,
    "ToolExamplePrompt"        -> Automatic
|>;

$modelAutoSettings[ "Anthropic", "Claude4" ] = <|
    "MaxContextTokens" -> 200000,
    "Multimodal"       -> True
|>;

$modelAutoSettings[ "Anthropic", "ClaudeOpus47Plus" ] = <|
    $modelAutoSettings[ "Anthropic", "Claude4" ],
    "MaxContextTokens" -> 1000000,
    "MaxTokens"        -> 64000,
    "Temperature"      -> Missing[ "NotSupported" ]
|>;

$modelAutoSettings[ "Anthropic", "Claude5" ] =
    $modelAutoSettings[ "Anthropic", "ClaudeOpus47Plus" ];

(* Cybersecurity refusals from these models are retried on Claude Opus 4.8: *)
Scan[
    ($modelAutoSettings[ "Anthropic", # ] = <| "RefusalFallbackModel" -> "claude-opus-4-8" |>) &,
    { "ClaudeFable5", "ClaudeFable51", "ClaudeFable52", "ClaudeOpus5", "ClaudeOpus55" }
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*AzureOpenAI*)
$modelAutoSettings[ "AzureOpenAI" ] = <| |>;

$modelAutoSettings[ "AzureOpenAI", Automatic ] = <|
    "ToolMethod"                 -> "Service",
    "ToolCallExamplePromptStyle" -> "Basic"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*DeepSeek*)
$modelAutoSettings[ "DeepSeek" ] = <| |>;

$modelAutoSettings[ "DeepSeek", "DeepSeekReasoner" ] = <|
    "HybridToolMethod"        -> False,
    (* Models that need user role tool responses might not accept the system role turn messages either: *)
    "PromptCacheOptimization" -> False,
    "ToolResponseRole"        -> "User"
|>;

$modelAutoSettings[ "DeepSeek", "DeepSeekChat" ] = <|
    "ToolMethod" -> "Service"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*GoogleGemini*)
$modelAutoSettings[ "GoogleGemini" ] = <| |>;

$modelAutoSettings[ "GoogleGemini", "GeminiPro" ] = <|
    "ToolsEnabled" -> False
|>;

$modelAutoSettings[ "GoogleGemini", "GeminiProVision" ] = <|
    "ToolsEnabled" -> False
|>;

$modelAutoSettings[ "GoogleGemini", "Gemini2" ] = <|
    "ForceSynchronous" -> False,
    "MaxContextTokens" -> 1047576,
    "Multimodal"       -> True,
    "ToolsEnabled"     -> True
|>;

$modelAutoSettings[ "GoogleGemini", "Gemini3" ] = <|
    "ForceSynchronous" -> False,
    "MaxContextTokens" -> 1047576,
    "Multimodal"       -> True,
    "ToolsEnabled"     -> True
|>;

$modelAutoSettings[ "GoogleGemini", Automatic ] = <|
    "PresencePenalty" -> Missing[ "NotSupported" ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*MistralAI*)
$modelAutoSettings[ "MistralAI" ] = <| |>;

$modelAutoSettings[ "MistralAI", Automatic ] = <|
    "EndToken"                -> None,
    (* The Mistral API rejects requests that end with a system message, which turn messages would give: *)
    "PromptCacheOptimization" -> False,
    "ToolMethod"              -> "Service",
    "PresencePenalty"         -> Missing[ "NotSupported" ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Ollama*)
$modelAutoSettings[ "Ollama" ] = <| |>;

$modelAutoSettings[ "Ollama", Automatic ] = <|
    "PresencePenalty" -> Missing[ "NotSupported" ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*OpenAI*)
$modelAutoSettings[ "OpenAI" ] = <| |>;

$modelAutoSettings[ "OpenAI", "GPT35" ] = <|
    "ToolMethod" -> "Service"
|>;

$modelAutoSettings[ "OpenAI", Automatic ] = <|
    "ToolMethod"                 -> "Service",
    "ToolCallExamplePromptStyle" -> "Basic"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*TogetherAI*)
$modelAutoSettings[ "TogetherAI" ] = <| |>;

$modelAutoSettings[ "TogetherAI", "DeepSeekReasoner" ] = <|
    "PromptCacheOptimization" -> False,
    "ToolResponseRole"        -> "User"
|>;

$modelAutoSettings[ "TogetherAI", "KimiK25" ] = <|
    (* "Reasoning" -> <| "enabled" -> False |> *) (* Waiting on bug 474121 *)
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*OpenRouter*)
$modelAutoSettings[ "OpenRouter" ] = <| |>;

(*
  * <https://web.archive.org/web/20260506040101/https://openrouter.ai/deepseek/deepseek-v4-flash>
    * Reasoning is on by default, only supports effort level "high" and "xhigh".
    * To turn off, use effort level "none": "Reasoning" -> <| "effort" -> "none" |>

  * 2026-05-05: Tried turning reasoning on with
        "Reasoning" -> <| "effort" -> "high" |>
    but the returned reasoning markup is not consistently cleaned. It seems Chatbook only handles well-formed think tags,
    so sometimes malformed leftover think tags such as `hink>` leak into visible output.

    The easy mitigation seems to be using
        "Reasoning" -> <| "effort" -> "none" |>
*)
$modelAutoSettings[ "OpenRouter", "DeepSeekFlash" ] = <|
    "Reasoning" -> <| "effort" -> "none" |>
|>;

$modelAutoSettings[ "OpenRouter", "KimiK25" ] = <|
    "ProviderPreferences" -> <|
        (* Some providers seem to have misconfigured inference stacks for this model,
           so we specify that OpenRouter should avoid selecting them. *)
        "ignore" -> {
            (* no response after tool call *)
            "deepinfra",
            "venice",

            (* stop tokens don't work *)
            "cloudflare",
            "siliconflow",
            "atlas-cloud",

            (* repeated punctuation issue across line breaks *)
            "novita"
        }
    |>,
    "Reasoning" -> <| "effort" -> "none" |>
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*xAI*)
(*
  * Grok model doc:
    * Grok-4.2: https://docs.x.ai/developers/models/grok-4.2
    * Grok-4: https://docs.x.ai/developers/models/grok-4
      * changes compared to Grok-3: https://web.archive.org/web/20260402072522/https://docs.x.ai/developers/models
    * Grok-3: https://docs.x.ai/developers/models/grok-3
    * streaming: https://web.archive.org/web/20260402153607/https://docs.x.ai/developers/model-capabilities/text/streaming
*)

$modelAutoSettings[ "xAI" ] = <| |>;

$modelAutoSettings[ "xAI", "Grok3" ] = <|
    "MaxContextTokens" -> 131072,
    "Multimodal"       -> False,
    "Reasoning"        -> False,
    "ToolsEnabled"     -> True
|>;

$modelAutoSettings[ "xAI", "Grok4" ] = <|
    "FrequencyPenalty" -> Missing[ "NotSupported" ],
    "MaxContextTokens" -> 256000,
    "Multimodal"       -> True,
    "PresencePenalty"  -> Missing[ "NotSupported" ],
    "Reasoning"        -> Missing[ "NotSupported" ], (* TODO: "Grok-4.*-non-reasoning" models need to be treated separately? *)
    "StopTokens"       -> Missing[ "NotSupported" ],
    "ToolsEnabled"     -> True
|>;

$modelAutoSettings[ "xAI", "Grok42" ] = <|
    $modelAutoSettings[ "xAI", "Grok4" ],
    "MaxContextTokens" -> 2000000
|>;

$modelAutoSettings[ "xAI", Automatic ] = <|
    "EndToken"         -> None,
    "ForceSynchronous" -> True,
    "ToolMethod"       -> "Service"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Any Service*)
$modelAutoSettings[ Automatic ] = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*gpt-4o*)
$modelAutoSettings[ Automatic, "GPT4Omni" ] = <|
    "HybridToolMethod"           -> True,
    "MaxContextTokens"           -> 128000,
    "ToolCallExamplePromptStyle" -> Automatic,
    "ToolMethod"                 -> Verbatim @ Automatic
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*gpt-4.1*)
$modelAutoSettings[ Automatic, "GPT41" ] = <|
    "EndToken"                   -> None,
    "HybridToolMethod"           -> True,
    "MaxContextTokens"           -> 1047576,
    "Multimodal"                 -> True,
    "TokenizerName"              -> "gpt-4o",
    "ToolCallExamplePromptStyle" -> Automatic,
    "ToolCallRetryMessage"       -> False,
    "ToolMethod"                 -> Verbatim @ Automatic
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*gpt-5*)
$modelAutoSettings[ Automatic, "GPT5" ] = <|
    "EnableResponses"            -> True,
    "HybridToolMethod"           -> False,
    "MaxContextTokens"           -> 400000,
    "Multimodal"                 -> True,
    "PresencePenalty"            -> Missing[ "NotSupported" ],
    "Reasoning"                  -> "Minimal",
    "StopTokens"                 -> Missing[ "NotSupported" ],
    "Temperature"                -> Missing[ "NotSupported" ],
    "TokenizerName"              -> "gpt-4o",
    "ToolCallExamplePromptStyle" -> "Basic",
    "ToolCallRetryMessage"       -> False,
    "ToolMethod"                 -> "Service"
|>;

$modelAutoSettings[ Automatic, "GPT51" ] = <|
    $modelAutoSettings[ Automatic, "GPT5" ],
    "Reasoning" -> "None"
|>;

$modelAutoSettings[ Automatic, "GPT52" ] = <|
    $modelAutoSettings[ Automatic, "GPT51" ],
    "EnabledBasePrompts"       -> { "FunctionRepositoryIntegration", "WolframLanguageEvaluatorToolInteractive" },
    "ExcludedBasePrompts"      -> { ParentList, "EscapedCharacters" },
    "ReplaceUnicodeCharacters" -> True
|>;

$modelAutoSettings[ Automatic, "GPT53" ] =
    $modelAutoSettings[ Automatic, "GPT52" ];

$modelAutoSettings[ Automatic, "GPT53Chat" ] = <|
    $modelAutoSettings[ Automatic, "GPT53" ],
    "MaxContextTokens" -> 128000,
    "Reasoning" -> "Medium" (* TODO: Doesn't support parameter value of 'none'. *)
|>;

$modelAutoSettings[ Automatic, "GPT54Plus" ] = <|
    $modelAutoSettings[ Automatic, "GPT53" ],
    "EndToken"                   -> None,
    "HybridToolMethod"           -> True,
    "MaxContextTokens"           -> 1050000,
    "Reasoning"                  -> "None", (* Doesn't work with tools in the completions endpoint *)
    "ReasoningEfforts"           -> { "None", "Low", "Medium", "High", "XHigh" },
    "ResponsesReasoning"         -> "Medium",
    "ToolCallExamplePromptStyle" -> Automatic,
    "ToolMethod"                 -> Verbatim @ Automatic
    (* TODO: We need to use "Service" for the tool method due to lack of stop-token support. What blocked this (tool
       outputs without images, and JSON arguments for code) is solved for the responses endpoint with
       "EnableCustomTools" (see "GPT6Plus" below), so these models can switch once LLMKit supports that endpoint for
       them. *)
|>;

$modelAutoSettings[ Automatic, "GPT54Mini" ] = <|
    "MaxContextTokens" -> 400000
|>;

$modelAutoSettings[ Automatic, "GPT56Plus" ] = <|
    $modelAutoSettings[ Automatic, "GPT54Plus" ],
    "ReasoningEfforts" -> { "None", "Low", "Medium", "High", "XHigh", "Max" }
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*gpt-6*)

(* The gpt-6 models reason by default, and several always do (gpt-6.1-sol, gpt-6.2-sol and the "astra" models reject
   the "None" and "Minimal" efforts). The chat completions endpoint doesn't allow function tools together with
   reasoning, so their tools only work through the responses endpoint. There they are called natively, and the ones
   that take code or long text are given as custom tools (plain text input instead of JSON, see `toCustomTools`), so
   the hybrid method isn't needed to avoid JSON syntax errors. Every gpt-6 model accepts these settings, so a new one
   doesn't need an entry of its own. *)
$modelAutoSettings[ Automatic, "GPT6Plus" ] = <|
    $modelAutoSettings[ Automatic, "GPT54Plus" ],
    "EnableCustomTools"  -> True,
    "EnabledBasePrompts" -> {
        "FunctionRepositoryIntegration",
        "WolframLanguageEvaluatorToolInteractive",
        (* These models follow their instructions closely, and without these they work out answers themselves when
           the documentation has a resource function for them, answer a request that leaves something open with only
           a question, and only show the result of code they evaluated (which the user can't put in a notebook): *)
        "FunctionRepositoryPreference",
        "ReasonableAssumptions",
        "WolframLanguageEvaluatorToolCode"
    },
    "HybridToolMethod"   -> False,
    "Reasoning"          -> "Medium",
    (* Every gpt-6 model accepts "Max" with the responses endpoint, which these models need for their tools: *)
    "ReasoningEfforts"   -> { "None", "Low", "Medium", "High", "XHigh", "Max" },
    "ResponsesRequired"  -> True,
    "ToolMethod"         -> "Service"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*OpenAI reasoning models*)

(* Note: Max tokens are halved for these models in order to leave room for reasoning *)
$modelAutoSettings[ Automatic, "O1Mini" ] = <|
    "ForceSynchronous"        -> False,
    "ConvertSystemRoleToUser" -> True,
    "MaxContextTokens"        -> 64000,
    "Multimodal"              -> False,
    "ToolsEnabled"            -> False
|>;

$modelAutoSettings[ Automatic, "O1" ] = <|
    "ForceSynchronous"           -> True,
    "HybridToolMethod"           -> False,
    "MaxContextTokens"           -> 100000,
    "Multimodal"                 -> True,
    "ToolCallExamplePromptStyle" -> "Basic",
    "ToolMethod"                 -> "Service"
|>;

$modelAutoSettings[ Automatic, "O3Mini" ] = <|
    "HybridToolMethod"           -> True,
    "MaxContextTokens"           -> 100000,
    "Multimodal"                 -> False,
    "ToolCallExamplePromptStyle" -> Automatic,
    "ToolMethod"                 -> Verbatim @ Automatic
|>;

$modelAutoSettings[ Automatic, "O3" ] = <|
    "ForceSynchronous"           -> True,
    "HybridToolMethod"           -> False,
    "MaxContextTokens"           -> 100000,
    "Multimodal"                 -> True,
    "StopTokens"                 -> Missing[ "NotSupported" ],
    "ToolCallExamplePromptStyle" -> "Basic",
    "ToolMethod"                 -> "Service"
|>;

$modelAutoSettings[ Automatic, "O4Mini" ] = <|
    "ForceSynchronous"           -> True,
    "HybridToolMethod"           -> False,
    "MaxContextTokens"           -> 100000,
    "Multimodal"                 -> True,
    "PresencePenalty"            -> Missing[ "NotSupported" ],
    "StopTokens"                 -> Missing[ "NotSupported" ],
    "Temperature"                -> Missing[ "NotSupported" ],
    "ToolCallExamplePromptStyle" -> "Basic",
    "ToolMethod"                 -> "Service"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(* DeepSeek *)
$modelAutoSettings[ Automatic, "DeepSeekFlash" ] = <|
    "EndToken"                -> None,
    "HybridToolMethod"        -> False,
    "MaxContextTokens"        -> 1048576,
    "Multimodal"              -> False,
    "PromptCacheOptimization" -> False,
    "ToolCallRetryMessage"    -> False,
    "ToolMethod"              -> "Simple",
    "ToolResponseRole"        -> "User"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(* Kimi *)
$modelAutoSettings[ Automatic, "KimiK25" ] = <|
    "EnabledBasePrompts"   -> { "FunctionRepositoryIntegration", "FunctionRepositoryFunctionSyntax", "ExpressionURIResults" },
    "EndToken"             -> None,
    "HybridToolMethod"     -> False,
    "MaxContextTokens"     -> 262144,
    "Multimodal"           -> True,
    "ToolCallRetryMessage" -> False,
    "ToolMethod"           -> "Simple"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Local models*)
$modelAutoSettings[ Automatic, "Qwen" ] = <|
    "PromptCacheOptimization" -> False,
    "ToolResponseRole"        -> "User"
|>;

$modelAutoSettings[ Automatic, "Nemotron" ] = <|
    "PromptCacheOptimization" -> False,
    "ToolResponseRole"        -> "User"
|>;

$modelAutoSettings[ Automatic, "Mistral" ] = <|
    "PromptCacheOptimization" -> False,
    "ToolResponseRole"        -> "User"
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Defaults*)
$modelAutoSettings[ Automatic, Automatic ] = <|
    "AppendCitations"           -> False,
    "ConvertSystemRoleToUser"   -> False,
    "EnabledBasePrompts"        -> { },
    "EndToken"                  -> "/end",
    "ExcludedBasePrompts"       -> { ParentList },
    "PresencePenalty"           -> 0.1,
    "PromptCacheOptimization"   -> True,
    "ProviderPreferences"       -> <| |>,
    "ReplaceUnicodeCharacters"  -> False,
    "ShowProgressText"          -> True,
    "SplitToolResponseMessages" -> False,
    "Temperature"               -> 0.7
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*autoModelSetting*)
autoModelSetting // beginDefinition;

autoModelSetting[ KeyValuePattern[ "Model" -> model_Association ], key_ ] :=
    autoModelSetting[ model, key ];

autoModelSetting[ model0_Association, key_String ] :=
    With[ { model = resolveFullModelSpec @ model0 },
        autoModelSetting[
            toBaseServiceName @ model[ "Service" ],
            model[ "Name" ],
            model[ "BaseID" ],
            model[ "Family" ],
            key
        ]
    ];

autoModelSetting[ service_String, name_, id_, family_, key_String ] :=
    autoModelSetting[ service, name, id, family, key ] =
        FirstCase[
            Unevaluated @ {
                (* Check in order of specificity: *)
                $modelAutoSettings[ service  , name     , key ],
                $modelAutoSettings[ service  , id       , key ],
                $modelAutoSettings[ service  , family   , key ],

                (* Check service-agnostic defaults: *)
                $modelAutoSettings[ Automatic, name     , key ],
                $modelAutoSettings[ Automatic, id       , key ],
                $modelAutoSettings[ Automatic, family   , key ],

                (* Check for service-level default: *)
                $modelAutoSettings[ service  , Automatic, key ],

                (* Check for global default: *)
                $modelAutoSettings[ Automatic, Automatic, key ]
            },
            e_ :> With[ { s = e },
                Replace[ s, HoldPattern[ Verbatim ][ v_ ] :> v ] /;
                    MatchQ[ s, Missing[ "NotSupported" ] | Except[ $$unspecified ] ]
            ]
        ];

autoModelSetting // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toBaseServiceName*)
toBaseServiceName // beginDefinition;

toBaseServiceName[ name_String ] :=
    With[ { base = StringDelete[ name, StartOfString~~("LLMKit"|"WolframAI"|"AITutor") ] },
        If[ base === "", name, base ]
    ];

toBaseServiceName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*dropModelUnsupportedParameters*)
dropModelUnsupportedParameters // beginDefinition;

dropModelUnsupportedParameters[ as_Association ] :=
    With[ { model = as[ "Model" ] },
        LogChatTiming @ dropModelUnsupportedParameters[ model, # ] &
    ];

dropModelUnsupportedParameters[ model_Association, config_Association ] := Enclose[
    Module[ { drop },
        drop = ConfirmMatch[ modelUnsupportedParameters[ model, config ], { ___String }, "Drop" ];
        KeyDrop[ config, drop ]
    ],
    throwInternalFailure
];

dropModelUnsupportedParameters[ Automatic, config_Association ] :=
    dropModelUnsupportedParameters[ config[ "Model" ], config ];

dropModelUnsupportedParameters[ model0: Except[ _Association ], config_Association ] :=
    With[ { model = resolveFullModelSpec @ model0 },
        dropModelUnsupportedParameters[ model, config ] /; AssociationQ @ model
    ];

dropModelUnsupportedParameters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*modelUnsupportedParameters*)
modelUnsupportedParameters // beginDefinition;

modelUnsupportedParameters[ as_, keys: { ___String } ] :=
    Select[ keys, autoModelSetting[ as, # ] === Missing[ "NotSupported" ] & ];

modelUnsupportedParameters[ as_, config_Association ] :=
    modelUnsupportedParameters[ as, Keys @ config ];

modelUnsupportedParameters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveReasoningEffort*)

(* Ordered weakest-to-strongest; a family's "ReasoningEfforts" is a subset of this: *)
$reasoningEffortScale = { "None", "Minimal", "Low", "Medium", "High", "XHigh", "Max" };

resolveReasoningEffort // beginDefinition;

(* A model given by name alone belongs to the same service that makeLLMConfiguration0 gives it: *)
resolveReasoningEffort[ settings: KeyValuePattern[ "Model" -> name_String ] ] :=
    resolveReasoningEffort @ <| settings, "Model" -> { serviceName @ name, name } |>;

resolveReasoningEffort[ settings: KeyValuePattern[ "Model" -> KeyValuePattern[ "Service" -> _String ] | { _String, _ } ] ] :=
    resolveReasoningEffort[
        settings[ "Reasoning" ],
        requestMethodReasoningEfforts[ settings, autoModelSetting[ settings, "ReasoningEfforts" ] ]
    ];

(* Without a model that can be resolved there are no declared levels to clamp to, so the value is kept, except that the
   "Off" spelling becomes "None": "off" is not an effort level of the Responses endpoint or of the services that take
   effort strings, and "none" is. False and None are kept, since some services turn reasoning off only with those
   (Anthropic, Ollama): *)
resolveReasoningEffort[ settings_Association ] :=
    reasoningOffToNone @ settings[ "Reasoning" ];

(* Families that declare no effort levels are left exactly as they were: *)
resolveReasoningEffort[ value_, Except[ { __String } ] ] := value;

(* Off, however the family spells it: *)
resolveReasoningEffort[ False | None, levels: { __String } ] := clampReasoningEffort[ "None", levels ];

resolveReasoningEffort[ effort_String, levels: { __String } ] :=
    clampReasoningEffort[ If[ StringMatchQ[ effort, "Off", IgnoreCase -> True ], "None", effort ], levels ];

(* Automatic, Inherited, Missing[ ... ], an explicit association, Quantity[ n, "Tokens" ]: *)
resolveReasoningEffort[ value_, levels_ ] := value;

resolveReasoningEffort // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reasoningOffToNone*)
reasoningOffToNone // beginDefinition;
reasoningOffToNone[ effort_String ] /; StringMatchQ[ effort, "Off", IgnoreCase -> True ] := "None";
reasoningOffToNone[ value_ ] := value;
reasoningOffToNone // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*requestMethodReasoningEfforts*)
requestMethodReasoningEfforts // beginDefinition;

(* "Max" is only accepted on the Responses endpoint (gpt-5.6 offers it there, but stops at "XHigh" on chat
   completions), so on chat completions it clamps to the next level down: *)
requestMethodReasoningEfforts[ KeyValuePattern[ "RequestMethod" -> "ChatCompletions" ], levels: { __String } ] :=
    DeleteCases[ levels, level_ /; StringMatchQ[ level, "Max", IgnoreCase -> True ] ];

requestMethodReasoningEfforts[ settings_, levels_ ] := levels;

requestMethodReasoningEfforts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*clampReasoningEffort*)
clampReasoningEffort // beginDefinition;

(* The family accepts the level as spelled, so use the family's own spelling: *)
clampReasoningEffort[ effort_String, levels: { __String } ] /;
    AnyTrue[ levels, StringMatchQ[ effort, #, IgnoreCase -> True ] & ] :=
    SelectFirst[ levels, StringMatchQ[ effort, #, IgnoreCase -> True ] & ];

(* Dropping the parameter would fall back to the vendor default, so clamp instead of dropping: *)
clampReasoningEffort[ "None", levels: { __String } ] := First @ SortBy[ levels, reasoningEffortIndex ];

clampReasoningEffort[ effort_String, levels: { __String } ] :=
    clampReasoningEffort[ reasoningEffortIndex @ effort, effort, levels ];

(* Not a level this scale knows about, so leave it alone: *)
clampReasoningEffort[ _Missing, effort_String, levels_ ] := effort;

(* The nearest supported level, ties resolving upward: *)
clampReasoningEffort[ want_Integer, effort_String, levels: { __String } ] :=
    With[ { known = Select[ levels, IntegerQ @ reasoningEffortIndex @ # & ] },
        If[ known === { },
            effort,
            First @ MinimalBy[ known, { Abs[ reasoningEffortIndex @ # - want ], -reasoningEffortIndex @ # } & ]
        ]
    ];

clampReasoningEffort // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reasoningEffortIndex*)
reasoningEffortIndex // beginDefinition;

reasoningEffortIndex[ effort_String ] :=
    SelectFirst[
        Range @ Length @ $reasoningEffortScale,
        StringMatchQ[ effort, $reasoningEffortScale[[ # ]], IgnoreCase -> True ] &,
        Missing[ ]
    ];

reasoningEffortIndex // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Defaults*)
$ChatAbort    = None;
$ChatPost     = None;
$ChatPre      = None;
$DefaultModel = <| "Service" -> "LLMKit", "Name" -> Automatic |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Handler Functions*)
$DefaultChatHandlerFunctions = <|
    "AppendCitationsEnd"    -> None,
    "AppendCitationsStart"  -> None,
    "ChatAbort"             :> $ChatAbort,
    "ChatPost"              :> $ChatPost,
    "ChatPre"               :> $ChatPre,
    "PromptGeneratorEnd"    -> None,
    "PromptGeneratorStart"  -> None,
    "ToolRequestReceived"   -> None,
    "ToolResponseGenerated" -> None
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Processing Functions*)
$DefaultChatProcessingFunctions = <|
    "CellToChatMessage"   -> CellToChatMessage,
    "ChatMessages"        -> (#1 &),
    "ChatSubmit"          -> Automatic,
    "FormatChatOutput"    -> FormatChatOutput,
    "FormatToolCall"      -> FormatToolCall,
    "WriteChatOutputCell" -> WriteChatOutputCell
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*$CurrentChatSettings*)
$CurrentChatSettings := If[ AssociationQ @ $currentChatSettings, $currentChatSettings, AbsoluteCurrentChatSettings[ ] ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AbsoluteCurrentChatSettings*)
AbsoluteCurrentChatSettings // beginDefinition;
AbsoluteCurrentChatSettings[ ] := catchMine @ AbsoluteCurrentChatSettings @ $FrontEnd;
AbsoluteCurrentChatSettings[ obj: $$feObj ] := catchMine @ absoluteCurrentChatSettings @ obj;
AbsoluteCurrentChatSettings[ obj: $$feObj, keys__String ] := catchMine @ absoluteCurrentChatSettings[ obj, keys ];
AbsoluteCurrentChatSettings // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*absoluteCurrentChatSettings*)
absoluteCurrentChatSettings // beginDefinition;

absoluteCurrentChatSettings[ obj: $$feObj ] := Enclose[
    Catch @ Module[ { cached, settings },
        cached = $absoluteCurrentSettingsCache @ obj;
        If[ AssociationQ @ cached, Throw @ cached ];
        settings = ConfirmBy[ absoluteCurrentChatSettings0 @ obj, AssociationQ, "Settings" ];
        If[ AssociationQ @ $absoluteCurrentSettingsCache,
            $absoluteCurrentSettingsCache[ obj ] = settings,
            settings
        ]
    ],
    throwInternalFailure
];

absoluteCurrentChatSettings[ obj: $$feObj, keys__ ] := Enclose[
    Module[ { settings },
        settings = ConfirmBy[ absoluteCurrentChatSettings @ obj, AssociationQ, "Settings" ];
        Replace[ settings @ keys, _Missing -> Inherited ]
    ],
    throwInternalFailure
];

absoluteCurrentChatSettings // endDefinition;


absoluteCurrentChatSettings0 // beginDefinition;
absoluteCurrentChatSettings0[ ] := absoluteCurrentChatSettings0 @ $FrontEnd;
absoluteCurrentChatSettings0[ obj: $$feObj ] := resolveAutoSettings @ currentChatSettings @ obj;
absoluteCurrentChatSettings0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveAutoSettings*)
resolveAutoSettings // beginDefinition;

(* Don't do anything if settings have already been resolved *)
resolveAutoSettings[ settings: KeyValuePattern[ "ResolvedAutoSettings" -> True ] ] :=
    settings;

(* Add additional settings and resolve actual LLMTool expressions *)
resolveAutoSettings[ settings0_Association ] := Enclose[
    Module[ { persona, combined, settings, resolved },

        If[ $catching, $currentChatSettings = settings0 ];

        persona = ConfirmMatch[ getLLMEvaluator @ settings0, _String |_Association | None, "LLMEvaluator" ];

        combined = If[ AssociationQ @ persona,
                       mergeChatSettings @ {
                           evaluateSettings @ settings0,
                           evaluateSettings @ DeleteCases[
                               KeyDrop[ persona, $nonInheritedPersonaValues ],
                               $$unspecified
                           ]
                       },
                       settings0
                   ];

        settings = ConfirmBy[ evaluateSettings @ combined, AssociationQ, "Evaluated" ];

        (* Evaluate initialization if defined: *)
        Lookup[ settings, { Initialization, "Initialization" } ];
        KeyDropFrom[ settings, { Initialization, "Initialization" } ];

        resolved = ConfirmBy[
            resolveAutoSettings0 @ <|
                settings,
                "HandlerFunctions"     -> getHandlerFunctions @ settings,
                "LLMEvaluator"         -> persona,
                "Model"                -> resolveFullModelSpec @ settings,
                "ProcessingFunctions"  -> getProcessingFunctions @ settings,
                "ResolvedAutoSettings" -> True,
                If[ StringQ @ settings[ "Tokenizer" ],
                    <|
                        "TokenizerName" -> getTokenizerName @ settings,
                        "Tokenizer"     -> Automatic
                    |>,
                    "TokenizerName" -> Automatic
                ]
            |>,
            AssociationQ,
            "Resolved"
        ];

        If[ $chatState,
            addHandlerArguments[ "ChatNotebookSettings" -> resolved ];

            (* TODO: this is not ideal *)
            $multimodalMessages      = TrueQ @ resolved[ "Multimodal" ];
            $tokenBudget             = makeTokenBudget @ resolved;
            $tokenPressure           = 0.0;
            $initialCellStringBudget = makeCellStringBudget @ resolved;
            $cellStringBudget        = $initialCellStringBudget;
            $conversionRules         = resolved[ "ConversionRules" ];
            $openToolCallBoxes       = resolved[ "OpenToolCallBoxes" ];
            $experimentalFeatures    = resolved[ "ExperimentalFeatures" ];
            $excludedBasePrompts     = DeleteDuplicates @ Select[ resolved[ "ExcludedBasePrompts" ], StringQ ];
            (* Folded code and tool call labels are only displayed as intended when the response is formatted in a
               notebook. The "ToolCallLabels" setting turns off the labels that the model writes, which the code that
               writes the prompts and tool schemas checks this way too (see toolCallLabelsQ): *)
            If[ TrueQ @ $headlessChat || ! TrueQ @ resolved[ "AutoFormat" ],
                $excludedBasePrompts = Join[ $excludedBasePrompts, { "CodeFolding", "ToolCallLabels" } ]
            ];
            If[ ! TrueQ @ resolved[ "ToolCallLabels" ],
                $excludedBasePrompts = Union[ $excludedBasePrompts, { "ToolCallLabels" } ]
            ];
            $disabledBasePrompts     = Complement[ $disabledBasePrompts, Flatten @ { resolved[ "EnabledBasePrompts" ] } ];
            $endToken                = resolved[ "EndToken" ];
            $serviceCaller           = resolved[ "ServiceCaller" ];

            If[ resolved[ "ShowProgressText" ] || resolved[ "ForceSynchronous" ], $showProgressText = True ];

            setLLMKitFlags @ resolved;
        ];
        If[ $catching, $currentChatSettings = resolved ];

        resolved
    ] // LogChatTiming[ "ResolveAutoSettings" ],
    throwInternalFailure
];

resolveAutoSettings // endDefinition;


resolveAutoSettings0 // beginDefinition;

(* Evaluate rhs of RuleDelayed settings to get final value *)
resolveAutoSettings0[ settings: KeyValuePattern[ _ :> _ ] ] :=
    resolveAutoSettings @ AssociationMap[ Apply @ Rule, settings ];

resolveAutoSettings0[ settings_Association ] := Enclose[
    Module[ { auto, sorted, resolved, override, result },
        auto     = ConfirmBy[ Select[ settings, SameAs @ Automatic ], AssociationQ, "Auto" ];
        sorted   = ConfirmBy[ <| KeyTake[ auto, $autoSettingKeyPriority ], auto |>, AssociationQ, "Sorted" ];
        resolved = ConfirmBy[ Fold[ resolveAutoSetting, settings, Normal @ sorted ], AssociationQ, "Resolved" ];
        override = ConfirmBy[ overrideSettings @ resolved, AssociationQ, "Override" ];
        If[ $chatState,
            If[ override[ "Assistance"    ], $AutomaticAssistance = True ];
            If[ override[ "WorkspaceChat" ], $WorkspaceChat       = True ];
            If[ override[ "SidebarChat"   ], $SidebarChat         = True ];
        ];
        (* Skills are resolved first, since they determine whether the skill tool is included: *)
        result = ConfirmBy[ resolveSkills @ KeySort @ override, AssociationQ, "ResolveSkills" ];
        result = ConfirmBy[ resolveTools @ result, AssociationQ, "ResolveTools" ];
        result = ConfirmBy[ resolvePromptGenerators @ result, AssociationQ, "ResolvePromptGenerators" ];
        If[ result[ "ToolMethod" ] === Automatic,
            result[ "ToolMethod" ] = chooseToolMethod @ result
        ];
        (* Stop tokens depend on the tool method, so they are resolved last unless they were given explicitly: *)
        If[ MatchQ[ settings[ "StopTokens" ], $$unspecified ],
            result[ "StopTokens" ] = autoStopTokens @ result
        ];

        ConfirmBy[ inheritModelSettings @ result, AssociationQ, "Result" ]
    ],
    throwInternalFailure
];

resolveAutoSettings0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoAssistPossibleQ*)
(* A cheap check that only gives False if "Assistance" cannot resolve to True in `resolveAutoSettings @ settings`: *)
autoAssistPossibleQ // beginDefinition;

autoAssistPossibleQ[ settings_Association ] := Or[
    TrueQ @ settings[ "Assistance" ],
    (* Persona values take precedence over the given settings: *)
    With[ { persona = getLLMEvaluator @ settings }, AssociationQ @ persona && TrueQ @ persona[ "Assistance" ] ],
    (* An Automatic value resolves to False unless there's a model-specific default: *)
    ! FreeQ[ $modelAutoSettings, _Association? (KeyExistsQ[ "Assistance" ]) ]
];

(* Let resolveAutoSettings handle anything else: *)
autoAssistPossibleQ[ _ ] := True;

autoAssistPossibleQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inheritModelSettings*)
inheritModelSettings // beginDefinition;

inheritModelSettings[ settings_Association ] := Enclose[
    Catch @ Module[ { usable, inherit, model, modelSettings, merged },
        usable = ConfirmBy[ KeyTake[ settings, $modelInheritedLists ], AssociationQ, "Usable" ];
        inherit = Keys @ Select[ usable, Not @* FreeQ[ ParentList|Inherited ] ];
        If[ inherit === { }, Throw @ settings ];
        model = ConfirmBy[ settings[ "Model" ], AssociationQ, "Model" ];

        modelSettings = Select[
            AssociationMap[ autoModelSetting[ model, # ] &, inherit ],
            MatchQ[ _List | ParentList | Inherited ]
        ];

        merged = ConfirmBy[ mergeChatSettings @ { modelSettings, settings }, AssociationQ, "Merged" ];

        Scan[ Function[ merged[ # ] //= DeleteDuplicates ], inherit ];

        merged
    ],
    throwInternalFailure
];

inheritModelSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*featureEnabledQ*)
featureEnabledQ // beginDefinition;
featureEnabledQ[ name_String ] := featureEnabledQ[ name, $experimentalFeatures ];
featureEnabledQ[ name_String, features_List ] := MemberQ[ features, name ];
featureEnabledQ[ name_String, settings_Association ] := featureEnabledQ[ name, settings[ "ExperimentalFeatures" ] ];
featureEnabledQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setLLMKitFlags*)
setLLMKitFlags // beginDefinition;
setLLMKitFlags[ as_ ] := setLLMKitFlags[ as[ "Authentication" ], as[ "Model", "Service" ] ];
setLLMKitFlags[ "LLMKit", service_String ] := ($llmKit = True; $llmKitService = service);
setLLMKitFlags[ "LLMKit", _ ] := $llmKit = True;
setLLMKitFlags[ _, _ ] := $llmKit = False;
setLLMKitFlags // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*overrideSettings*)
overrideSettings // beginDefinition;

overrideSettings[ settings_Association ] := <|
    settings,
    If[ llmKitQ @ settings, $llmKitOverrides, <| |> ]
|>;

overrideSettings // endDefinition;

(* TODO: these shouldn't be mutually exclusive: *)
$llmKitOverrides = <| "Authentication" -> "LLMKit" |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*llmKitQ*)
llmKitQ // beginDefinition;

llmKitQ[ as_Association ] := TrueQ @ Or[
    as[ "Authentication"          ] === "LLMKit",
    as[ "Model", "Service"        ] === "LLMKit",
    as[ "Model", "Authentication" ] === "LLMKit"
];

llmKitQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluateSettings*)
(* Evaluate rhs of RuleDelayed settings to get final value *)
evaluateSettings // beginDefinition;
evaluateSettings[ settings_? AssociationQ ] := AssociationMap[ Apply @ Rule, settings ];
evaluateSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resolveAutoSetting*)
resolveAutoSetting // beginDefinition;
resolveAutoSetting[ settings_, key_ -> value_ ] := <| settings, key -> resolveAutoSetting0[ settings, key ] |>;
resolveAutoSetting // endDefinition;


resolveAutoSetting0 // beginDefinition;

(* Some models only accept reasoning together with tools on the Responses endpoint, so they declare a separate default
   for it (e.g. GPT-5.4+, whose "Reasoning" default is "None" elsewhere): *)
resolveAutoSetting0[ as: KeyValuePattern[ "RequestMethod" -> "Responses" ], "Reasoning" ] :=
    With[ { s = autoModelSetting[ as, "ResponsesReasoning" ] },
        s /; MatchQ[ s, Missing[ "NotSupported" ] | Except[ $$unspecified ] ]
    ];

(* See if model-specific default is defined: *)
resolveAutoSetting0[ as_, name_String ] :=
    With[ { s = autoModelSetting[ as, name ] },
        s /; MatchQ[ s, Missing[ "NotSupported" ] | Except[ $$unspecified ] ]
    ];

(* Otherwise resolve defaults normally: *)
resolveAutoSetting0[ as_, "AllowSelectionContext"          ] := TrueQ[ $WorkspaceChat || $SidebarChat ];
resolveAutoSetting0[ as_, "AppName"                        ] := $defaultAppName;
resolveAutoSetting0[ as_, "Assistance"                     ] := False;
resolveAutoSetting0[ as_, "Authentication"                 ] := autoAuthentication @ as;
resolveAutoSetting0[ as_, "AutoSaveConversations"          ] := autoSaveConversationsQ @ as;
resolveAutoSetting0[ as_, "BypassResponseChecking"         ] := bypassResponseCheckingQ @ as;
resolveAutoSetting0[ as_, "ChatInputIndicator"             ] := "\|01f4ac";
resolveAutoSetting0[ as_, "DynamicAutoFormat"              ] := dynamicAutoFormatQ @ as;
resolveAutoSetting0[ as_, "EnableLLMServices"              ] := $useLLMServices;
resolveAutoSetting0[ as_, "ExperimentalFeatures"           ] := autoExperimentalFeatures @ as;
resolveAutoSetting0[ as_, "ForceSynchronous"               ] := forceSynchronousQ @ as;
resolveAutoSetting0[ as_, "HandlerFunctionsKeys"           ] := chatHandlerFunctionsKeys @ as;
resolveAutoSetting0[ as_, "HybridToolMethod"               ] := hybridToolMethodQ @ as;
resolveAutoSetting0[ as_, "IncludeHistory"                 ] := Automatic;
resolveAutoSetting0[ as_, "MaxCellStringLength"            ] := chooseMaxCellStringLength @ as;
resolveAutoSetting0[ as_, "MaxContextTokens"               ] := autoMaxContextTokens @ as;
resolveAutoSetting0[ as_, "MaxOutputCellStringLength"      ] := chooseMaxOutputCellStringLength @ as;
resolveAutoSetting0[ as_, "MaxTokens"                      ] := autoMaxTokens @ as;
resolveAutoSetting0[ as_, "MaxToolResponses"               ] := autoMaxToolResponses @ as;
resolveAutoSetting0[ as_, "Multimodal"                     ] := multimodalQ @ as;
resolveAutoSetting0[ as_, "NotebookWriteMethod"            ] := "PreemptiveLink";
resolveAutoSetting0[ as_, "OpenToolCallBoxes"              ] := openToolCallBoxesQ @ as;
resolveAutoSetting0[ as_, "PromptGeneratorMessagePosition" ] := 2;
resolveAutoSetting0[ as_, "PromptGeneratorMessageRole"     ] := "System";
resolveAutoSetting0[ as_, "PromptGenerators"               ] := { };
resolveAutoSetting0[ as_, "RequestMethod"                  ] := chooseRequestMethod @ as;
resolveAutoSetting0[ as_, "ShowMinimized"                  ] := Automatic;
resolveAutoSetting0[ as_, "StreamingOutputMethod"          ] := "PartialDynamic";
resolveAutoSetting0[ as_, "TabbedOutput"                   ] := ! $cloudNotebooks;
resolveAutoSetting0[ as_, "TokenBudgetMultiplier"          ] := 1;
resolveAutoSetting0[ as_, "Tokenizer"                      ] := getTokenizer @ as;
resolveAutoSetting0[ as_, "TokenizerName"                  ] := getTokenizerName @ as;
resolveAutoSetting0[ as_, "ToolCallExamplePromptStyle"     ] := chooseToolExamplePromptStyle @ as;
resolveAutoSetting0[ as_, "ToolCallFrequency"              ] := Automatic;
resolveAutoSetting0[ as_, "ToolCallLabels"                 ] := True;
resolveAutoSetting0[ as_, "ToolCallRetryMessage"           ] := toolCallRetryMessageQ @ as;
resolveAutoSetting0[ as_, "ToolExamplePrompt"              ] := chooseToolExamplePromptSpec @ as;
resolveAutoSetting0[ as_, "ToolResponseRole"               ] := chooseToolResponseRole @ as;
resolveAutoSetting0[ as_, "ToolsEnabled"                   ] := toolsEnabledQ @ as;
resolveAutoSetting0[ as_, "TrackScrollingWhenPlaced"       ] := scrollOutputQ @ as;
resolveAutoSetting0[ as_, key_String                       ] := Automatic;
resolveAutoSetting0 // endDefinition;

(* Settings that require other settings to be resolved first: *)
$autoSettingKeyDependencies = <|
    "Authentication"             -> "Model",
    "AutoSaveConversations"      -> { "AppName", "ConversationUUID" },
    "BypassResponseChecking"     -> "ForceSynchronous",
    "ExperimentalFeatures"       -> { "WolframAlphaCAGEnabled", "WebSearchRAGMethod", "PromptGenerators" },
    "ForceSynchronous"           -> "Model",
    "HandlerFunctionsKeys"       -> "EnableLLMServices",
    "HybridToolMethod"           -> { "Model", "ToolsEnabled", "ToolMethod" },
    "MaxCellStringLength"        -> { "Model", "MaxContextTokens" },
    "MaxContextTokens"           -> { "Authentication", "Model" },
    "MaxOutputCellStringLength"  -> "MaxCellStringLength",
    "MaxTokens"                  -> "Model",
    "MaxToolResponses"           -> "PromptCacheOptimization",
    "Multimodal"                 -> { "EnableLLMServices", "Model" },
    "OpenToolCallBoxes"          -> "SendToolResponse",
    "Reasoning"                  -> "RequestMethod",
    "RequestMethod"              -> { "Authentication", "Model" },
    "Tokenizer"                  -> "TokenizerName",
    "TokenizerName"              -> "Model",
    "ToolCallExamplePromptStyle" -> { "Model", "ToolsEnabled" },
    "ToolCallRetryMessage"       -> { "Authentication", "Model" },
    "ToolExamplePrompt"          -> "Model",
    "ToolResponseRole"           -> { "RequestMethod", "ToolMethod" },
    "Tools"                      -> { "LLMEvaluator", "ToolsEnabled" },
    "ToolsEnabled"               -> { "Model", "ToolCallFrequency" }
|>;

(* Sort topologically so dependencies will be satisfied in order: *)
$autoSettingKeyPriority := Enclose[
    $autoSettingKeyPriority = ConfirmMatch[
        DeleteDuplicates @ Prepend[
            TopologicalSort @ Flatten @ KeyValueMap[
                Thread @* Reverse @* Rule,
                $autoSettingKeyDependencies
            ],
            "Model"
        ],
        { __String? StringQ }
    ],
    throwInternalFailure[ $autoSettingKeyPriority, ## ] &
];

(* TODO: resolve these automatic values here:
    * BasePrompt (might not be possible here)
    * ChatContextPreprompt
*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseRequestMethod*)
(* TODO: This should also choose "Responses" for every "EnableResponses" model with the "LLMKit" service as soon as
         the server supports it. *)
chooseRequestMethod // beginDefinition;

(* LLMKit is also used for OpenAI models when authenticating with LLMKit. For now, it only uses the responses endpoint
   for models that can't use their tools without it ("ResponsesRequired" in $modelAutoSettings): *)
chooseRequestMethod[ as_Association? llmKitQ ] :=
    If[ TrueQ @ autoModelSetting[ as, "ResponsesRequired" ] && TrueQ @ $responsesAPIAvailable,
        "Responses",
        "ChatCompletions"
    ];

chooseRequestMethod[ as_Association ] :=
    chooseRequestMethod[ as, serviceName @ as, TrueQ @ autoModelSetting[ as, "EnableResponses" ] ];

(* Models that support the responses endpoint set "EnableResponses" in $modelAutoSettings: *)
chooseRequestMethod[ as_, "OpenAI", True ] :=
    If[ TrueQ @ $responsesAPIAvailable, "Responses", "ChatCompletions" ];

chooseRequestMethod[ as_, service_, enabled_ ] := "ChatCompletions";

chooseRequestMethod // endDefinition;


(* The responses endpoint requires LLMFunctions 2.4.0+ and LLMConnections 1.1.0+: *)
$responsesAPIAvailable := $responsesAPIAvailable = TrueQ @ And[
    pacletVersionAtLeastQ[ "Wolfram/LLMFunctions", "2.4.0" ],
    pacletVersionAtLeastQ[ "LLMConnections", "1.1.0" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoExperimentalFeatures*)
autoExperimentalFeatures // beginDefinition;

autoExperimentalFeatures[ as_Association ] := {
    If[ TrueQ @ as[ "WolframAlphaCAGEnabled" ] || MemberQ[ as[ "PromptGenerators" ], "RelatedWolframAlphaResults" ],
        "RelatedWolframAlphaResults",
        Nothing
    ],
    If[ MatchQ[ as[ "WebSearchRAGMethod" ], "Tavily" ] || MemberQ[ as[ "PromptGenerators" ], "WebSearch" ],
        "RelatedWebSearchResults",
        Nothing
    ]
};

autoExperimentalFeatures // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*hybridToolMethodQ*)
hybridToolMethodQ // beginDefinition;
hybridToolMethodQ[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := False;
hybridToolMethodQ[ KeyValuePattern[ "ToolMethod" -> "Service" ] ] := False;
hybridToolMethodQ[ as_Association ] := hybridToolMethodQ[ as, as[ "Model" ] ];
hybridToolMethodQ[ as_, $$hybridToolModel ] := True;
hybridToolMethodQ[ as_, _ ] := False;
hybridToolMethodQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallRetryMessageQ*)
toolCallRetryMessageQ // beginDefinition;
toolCallRetryMessageQ[ as_Association ] := llmKitQ @ as;
toolCallRetryMessageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoAuthentication*)
autoAuthentication // beginDefinition;
autoAuthentication[ as_Association ] := autoAuthentication[ as, as[ "Model" ] ];
autoAuthentication[ as_, KeyValuePattern[ "Authentication" -> auth: Except[ $$unspecified ] ] ] := auth;
autoAuthentication[ as_, KeyValuePattern[ "Service" -> "LLMKit" ] ] := "LLMKit";
autoAuthentication[ as_, auth_ ] := Automatic;
autoAuthentication // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*openToolCallBoxesQ*)
openToolCallBoxesQ // beginDefinition;
openToolCallBoxesQ[ as_Association ] := If[ as[ "SendToolResponse" ] === False, True, Automatic ];
openToolCallBoxesQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*bypassResponseCheckingQ*)
bypassResponseCheckingQ // beginDefinition;
bypassResponseCheckingQ[ as_Association ] := TrueQ @ as[ "ForceSynchronous" ];
bypassResponseCheckingQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*forceSynchronousQ*)
forceSynchronousQ // beginDefinition;
forceSynchronousQ[ as_Association ] := serviceName @ as === "GoogleGemini";
forceSynchronousQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoSaveConversationsQ*)
autoSaveConversationsQ // beginDefinition;
autoSaveConversationsQ[ as_Association ] := TrueQ[ StringQ @ as[ "AppName" ] && StringQ @ as[ "ConversationUUID" ] ];
autoSaveConversationsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseToolMethod*)
chooseToolMethod // beginDefinition;
chooseToolMethod[ as_Association ] := chooseToolMethod[ as, as[ "Tools" ] ];
chooseToolMethod[ as_, tools_List ] := If[ AllTrue[ tools, simpleToolQ ], "Simple", Automatic ];
chooseToolMethod[ as_, _ ] := Automatic;
chooseToolMethod // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*simpleToolQ*)
simpleToolQ // beginDefinition;
(* The skill tool is built for each chat, so it's not in $DefaultTools, but its parameters are simple strings: *)
simpleToolQ[ tool_? skillToolQ ] := True;
simpleToolQ[ tool_ ] := simpleToolQ[ tool, $DefaultTools ];
simpleToolQ[ name_String, default_Association ] := KeyExistsQ[ default, name ];
simpleToolQ[ tool: HoldPattern[ _LLMTool ], default_Association ] := MemberQ[ default, tool ];
simpleToolQ[ _, default_Association ] := False;
simpleToolQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseToolExamplePromptSpec*)
chooseToolExamplePromptSpec // beginDefinition;
chooseToolExamplePromptSpec[ as_Association ] := chooseToolExamplePromptSpec[ as, as[ "Model" ] ];
chooseToolExamplePromptSpec[ as_, model_String ] := autoToolExamplePromptSpec[ "OpenAI" ];
chooseToolExamplePromptSpec[ as_, { service_String, _String } ] := autoToolExamplePromptSpec @ service;
chooseToolExamplePromptSpec[ as_, model_Association ] := autoToolExamplePromptSpec @ model[ "Service" ];
chooseToolExamplePromptSpec // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*autoToolExamplePromptSpec*)
autoToolExamplePromptSpec // beginDefinition;
autoToolExamplePromptSpec[ _ ] := Automatic;
autoToolExamplePromptSpec // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseToolExamplePromptStyle*)
chooseToolExamplePromptStyle // beginDefinition;
chooseToolExamplePromptStyle[ KeyValuePattern[ "ToolsEnabled" -> False ] ] := None;
chooseToolExamplePromptStyle[ settings_Association ] := chooseToolExamplePromptStyle[ settings, settings[ "Model" ] ];
chooseToolExamplePromptStyle[ _, as_Association ] := autoToolExamplePromptStyle[ as[ "Service" ], as[ "Family" ] ];
chooseToolExamplePromptStyle // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*autoToolExamplePromptStyle*)
autoToolExamplePromptStyle // beginDefinition;

autoToolExamplePromptStyle[ service_, family_ ] := autoToolExamplePromptStyle[ service, family ] =
    autoToolExamplePromptStyle0[ service, family ];

autoToolExamplePromptStyle // endDefinition;


autoToolExamplePromptStyle0 // beginDefinition;

(* By service: *)
autoToolExamplePromptStyle0[ "AzureOpenAI", _ ] := "ChatML";
autoToolExamplePromptStyle0[ "OpenAI"     , _ ] := "ChatML";
autoToolExamplePromptStyle0[ "Anthropic"  , _ ] := "XML";

(* By model family: *)
autoToolExamplePromptStyle0[ _, "Phi"           ] := "Phi";
autoToolExamplePromptStyle0[ _, "Llama"         ] := "Llama";
autoToolExamplePromptStyle0[ _, "Gemma"         ] := "Gemma";
autoToolExamplePromptStyle0[ _, "Qwen"          ] := "ChatML";
autoToolExamplePromptStyle0[ _, "Nemotron"      ] := "Nemotron";
autoToolExamplePromptStyle0[ _, "Mistral"       ] := "Instruct";
autoToolExamplePromptStyle0[ _, "DeepSeekCoder" ] := "DeepSeekCoder";

(* Default: *)
autoToolExamplePromptStyle0[ _, _ ] := "Basic";

autoToolExamplePromptStyle0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseToolResponseRole*)
chooseToolResponseRole // beginDefinition;
chooseToolResponseRole[ as_Association ] := chooseToolResponseRole[ as[ "RequestMethod" ], as[ "ToolMethod" ] ];
chooseToolResponseRole[ _, "Service" ] := Automatic;
chooseToolResponseRole[ "Responses", _ ] := "User";
chooseToolResponseRole[ _, _ ] := "System";
chooseToolResponseRole // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoStopTokens*)
autoStopTokens // beginDefinition;

autoStopTokens[ as_Association ] :=
    If[ stopTokensSupportedQ @ as, chooseStopTokens @ as, Missing[ "NotSupported" ] ];

autoStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*stopTokensSupportedQ*)
stopTokensSupportedQ // beginDefinition;

stopTokensSupportedQ[ KeyValuePattern[ "StopTokens" -> Missing[ "NotSupported" ] ] ] :=
    False;

(* The responses endpoint does not support stop tokens: *)
stopTokensSupportedQ[ KeyValuePattern[ "RequestMethod" -> "Responses" ] ] :=
    False;

(* Explicitly given stop tokens are kept in the settings, so the model needs to be checked too: *)
stopTokensSupportedQ[ KeyValuePattern[ "Model" -> model_Association ] ] :=
    autoModelSetting[ model, "StopTokens" ] =!= Missing[ "NotSupported" ];

stopTokensSupportedQ[ _Association ] :=
    True;

stopTokensSupportedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*chooseStopTokens*)

(* The stop tokens needed for the given settings, regardless of whether the model supports them. When it doesn't,
   these are detected client-side instead (see `emulatedStopTokens` in SendChat.wl). *)
chooseStopTokens // beginDefinition;

chooseStopTokens[ KeyValuePattern[ "ToolsEnabled" -> False ] ] :=
    If[ TrueQ @ $AutomaticAssistance, { "[INFO]" }, None ];

chooseStopTokens[ as_Association ] := Replace[
    DeleteDuplicates @ Flatten @ {
        methodStopTokens[ as[ "ToolMethod" ], as[ "EndToken" ] ],
        styleStopTokens @ as[ "ToolCallExamplePromptStyle" ],
        If[ TrueQ @ $AutomaticAssistance, "[INFO]", Nothing ]
    },
    { } -> None
];

chooseStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*methodStopTokens*)
methodStopTokens // beginDefinition;
methodStopTokens[ "Simple"        , end_ ] := Select[ { "\n/exec", end }, StringQ ];
methodStopTokens[ "Service"       , end_ ] := Select[ { end }, StringQ ];
methodStopTokens[ "Textual"|"JSON", end_ ] := Select[ { "ENDTOOLCALL", end }, StringQ ];
methodStopTokens[ _               , end_ ] := Select[ { "ENDTOOLCALL", "\n/exec", end }, StringQ ];
methodStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*styleStopTokens*)
styleStopTokens // beginDefinition;
styleStopTokens[ "Phi"           ] := { "<|user|>", "<|assistant|>" };
styleStopTokens[ "Llama"         ] := { "<|start_header_id|>" };
styleStopTokens[ "Gemma"         ] := { "<start_of_turn>" };
styleStopTokens[ "Nemotron"      ] := { "<extra_id_0>", "<extra_id_1>" };
styleStopTokens[ "DeepSeekCoder" ] := { "<\:ff5cbegin\:2581of\:2581sentence\:ff5c>" };
styleStopTokens[ _String | None  ] := { };
styleStopTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseMaxCellStringLength*)
(* FIXME: need to hook into token pressure to gradually decrease limits *)
chooseMaxCellStringLength // beginDefinition;
chooseMaxCellStringLength[ as_Association ] := chooseMaxCellStringLength[ as, as[ "MaxContextTokens" ] ];
chooseMaxCellStringLength[ as_, Infinity ] := Infinity;
chooseMaxCellStringLength[ as_, tokens: $$size ] := Min[ Ceiling[ $defaultMaxCellStringLength * tokens / 2^14 ], 2^14 ];
chooseMaxCellStringLength // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*chooseMaxOutputCellStringLength*)
chooseMaxOutputCellStringLength // beginDefinition;
chooseMaxOutputCellStringLength[ as_Association ] := chooseMaxOutputCellStringLength[ as, as[ "MaxCellStringLength" ] ];
chooseMaxOutputCellStringLength[ as_, size: $$size ] := Min[ Ceiling[ size / 10 ], 1000 ];
chooseMaxOutputCellStringLength // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoMaxContextTokens*)
autoMaxContextTokens // beginDefinition;
autoMaxContextTokens[ as_? ollamaQ ] := serviceMaxContextTokens @ as;
autoMaxContextTokens[ as_Association? llmKitQ ] := Min[ 2^16, autoMaxContextTokens[ as, as[ "Model" ] ] ];
autoMaxContextTokens[ as_Association ] := autoMaxContextTokens[ as, as[ "Model" ] ];
autoMaxContextTokens[ as_, model_ ] := autoMaxContextTokens[ as, model, toModelName @ model ];
autoMaxContextTokens[ _, _, name_String ] := autoMaxContextTokens0 @ name;
autoMaxContextTokens[ _, _, Automatic ] := 2^16;
autoMaxContextTokens // endDefinition;

autoMaxContextTokens0 // beginDefinition;
autoMaxContextTokens0[ name_String ] := autoMaxContextTokens0 @ StringSplit[ name, "-"|Whitespace ];
autoMaxContextTokens0[ { ___, "o1"                          , ___ } ] := 2^17;
autoMaxContextTokens0[ { ___, "gpt"|"chatgpt", "4o"         , ___ } ] := 2^17;
autoMaxContextTokens0[ { ___, "gpt", "4", "vision"          , ___ } ] := 2^17;
autoMaxContextTokens0[ { ___, "gpt", "4", "turbo"           , ___ } ] := 2^17;
autoMaxContextTokens0[ { ___, "claude", "2"                 , ___ } ] := 10^5;
autoMaxContextTokens0[ { ___, "claude", "2.1"|"3"           , ___ } ] := 2*10^5;
autoMaxContextTokens0[ { ___, "16k"                         , ___ } ] := 2^14;
autoMaxContextTokens0[ { ___, "32k"                         , ___ } ] := 2^15;
autoMaxContextTokens0[ { ___, "gpt", "4"                    , ___ } ] := 2^13;
autoMaxContextTokens0[ { ___, "gpt", "3.5"                  , ___ } ] := 2^12;
autoMaxContextTokens0[ { ___, "chat", "bison", "001"        , ___ } ] := 20000;
autoMaxContextTokens0[ { ___, "gemini", ___, "pro", "vision", ___ } ] := 12288;
autoMaxContextTokens0[ { ___, "gemini", ___, "pro"          , ___ } ] := 30720;
autoMaxContextTokens0[ { ___, "phi3.5"                      , ___ } ] := 2^17;
autoMaxContextTokens0[ _List                                        ] := 2^16;
autoMaxContextTokens0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*ollamaQ*)
ollamaQ // beginDefinition;
ollamaQ[ as_Association ] := MatchQ[ serviceName @ as, "Ollama"|"ollama" ];
ollamaQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serviceMaxContextTokens*)
serviceMaxContextTokens // beginDefinition;

serviceMaxContextTokens[ settings_Association ] :=
    serviceMaxContextTokens[ serviceName @ settings, toModelName @ settings ];

serviceMaxContextTokens[ service_String, name_String ] :=
    Module[ { max },
        (* Like LLMServices requests, start a local Ollama server if needed instead of asking the user in a dialog: *)
        max = Quiet @ Block[ { Ollama`IssueDialogsQ = False },
            ServiceExecute[ service, "ModelContextLength", { "Model" -> name } ]
        ];
        If[ TrueQ @ Positive @ max,
            serviceMaxContextTokens[ service, name ] = Floor @ max,
            autoMaxContextTokens0 @ name
        ]
    ];

(* The service chooses the model, so there's no specific model to query (same default as autoMaxContextTokens): *)
serviceMaxContextTokens[ _String, Automatic ] := 2^16;

serviceMaxContextTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoMaxTokens*)
autoMaxTokens // beginDefinition;
autoMaxTokens[ as_Association ] := autoMaxTokens[ as, as[ "Model" ] ];
autoMaxTokens[ as_, model_ ] := autoMaxTokens[ as, model, toModelName @ model ];
autoMaxTokens[ as_, model_, name: _String|Automatic ] := Lookup[ $maxTokensTable, name, Automatic ];
autoMaxTokens // endDefinition;

(* FIXME: this should be something queryable from LLMServices: *)
$maxTokensTable = <|
    "gpt-4-vision-preview" -> 4096,
    "gpt-4-1106-preview"   -> 4096
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoMaxToolResponses*)
(* With prompt cache optimization, the request after each tool call can reuse the cached prompt prefix of the one before
   it, so more tool calls are allowed per turn: *)
autoMaxToolResponses // beginDefinition;
autoMaxToolResponses[ as_Association ] := If[ promptCacheOptimizationQ @ as, 25, 5 ];
autoMaxToolResponses // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*multimodalQ*)
multimodalQ // beginDefinition;
multimodalQ[ as_Association ] := multimodalModelQ @ Lookup[ as, "Model", "UnknownModel" ];
multimodalQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getLLMEvaluator*)
getLLMEvaluator // beginDefinition;
getLLMEvaluator[ as_Association ] := getLLMEvaluator[ as, Lookup[ as, "LLMEvaluator" ] ];

getLLMEvaluator[ as_, name_String ] :=
    (* If there isn't any information on `name`, getNamedLLMEvaluator just returns `name`; if that happens, avoid
       infinite recursion by just returning *)
    Replace[ getNamedLLMEvaluator @ name,
             {
                name   -> name,
                other_ :> getLLMEvaluator[ as, other ]
            }
    ];

getLLMEvaluator[ as_, evaluator_Association ] := evaluator;
getLLMEvaluator[ _, _ ] := None;
getLLMEvaluator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getNamedLLMEvaluator*)
getNamedLLMEvaluator // beginDefinition;
getNamedLLMEvaluator[ name_String ] := getNamedLLMEvaluator[ name, GetCachedPersonaData @ name ];
getNamedLLMEvaluator[ name_String, evaluator_Association ] := Append[ evaluator, "LLMEvaluatorName" -> name ];
getNamedLLMEvaluator[ name_String, _Missing ] := tryPromptRepositoryPersona @ name;
getNamedLLMEvaluator[ name_String, _ ] := name;
getNamedLLMEvaluator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*tryPromptRepositoryPersona*)
tryPromptRepositoryPersona // beginDefinition;

tryPromptRepositoryPersona[ name_String ] := Enclose[
    Catch @ Module[ { ro, config, persona, prompts },

        ro = Block[ { PrintTemporary }, Quiet @ ResourceObject[ "Prompt" -> name ] ];
        If[ ! MatchQ[ ro, _ResourceObject ], Throw @ name ];

        config = ro[ "LLMConfiguration" ][ "Data" ];
        If[ ! AssociationQ @ config, Throw @ name ];

        persona = DeleteCases[ config, $$unspecified ];

        prompts = Replace[ persona[ "Prompts" ], _Missing :> { } ];

        If[ MatchQ[ prompts, _List|_String|_TemplateObject|_LLMPromptGenerator ],
            persona[ "Prompts" ] = Flatten @ { prompts }
        ];

        tryPromptRepositoryPersona[ name ] = Append[ persona, "LLMEvaluatorName" -> name ]
    ],
    throwInternalFailure
];

tryPromptRepositoryPersona // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolsEnabledQ*)
$$disabledToolsModel = Alternatives[
    "chat-bison-001",
    "gemini-1.0-pro" ~~ ___,
    "gemini-pro-vision",
    "gemini-pro"
];

toolsEnabledQ // beginDefinition;
toolsEnabledQ[ KeyValuePattern[ "ToolsEnabled" -> enabled: True|False ] ] := enabled;
toolsEnabledQ[ KeyValuePattern[ "ToolCallFrequency" -> freq: (_Integer|_Real)? NonPositive ] ] := False;
toolsEnabledQ[ model_Association ] := With[ { e = autoModelSetting[ model, "ToolsEnabled" ] }, e /; BooleanQ @ e ];
toolsEnabledQ[ KeyValuePattern[ "Model" -> model_ ] ] := toolsEnabledQ @ toModelName @ model;
toolsEnabledQ[ model: KeyValuePattern @ { "Service" -> _, "Name" -> _ } ] := toolsEnabledQ @ toModelName @ model;
toolsEnabledQ[ { service_String, name_String } ] := toolsEnabledQ @ <| "Service" -> service, "Name" -> name |>;
toolsEnabledQ[ model_String ] := ! StringMatchQ[ model, $$disabledToolsModel, IgnoreCase -> True ];
toolsEnabledQ[ ___ ] := False;
toolsEnabledQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*dynamicSplitQ*)
dynamicSplitQ // beginDefinition;
dynamicSplitQ[ _ ] /; $headlessChat := False;
dynamicSplitQ[ as_Association ] := dynamicSplitQ @ Lookup[ as, "StreamingOutputMethod", Automatic ];
dynamicSplitQ[ sym_Symbol ] := dynamicSplitQ @ SymbolName @ sym;
dynamicSplitQ[ "PartialDynamic"|"Automatic"|"Inherited" ] := True;
dynamicSplitQ[ "FullDynamic"|"Dynamic"|"None" ] := False;
dynamicSplitQ[ other_ ] := (messagePrint[ "InvalidStreamingOutputMethod", other ]; True);
dynamicSplitQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CurrentChatSettings*)

(* TODO: need to support something like CurrentChatSettings[scope, {"key1", "key2", ...}] for nested values *)

GeneralUtilities`SetUsage[ CurrentChatSettings, "\
CurrentChatSettings[] gives the current global chat settings.
CurrentChatSettings[\"key$\"] gives the global setting for the specified key.
CurrentChatSettings[obj$] gives all settings scoped by obj$.
CurrentChatSettings[obj$, \"key$\"] gives the setting scoped by obj$ for the specified key.
CurrentChatSettings[obj$, $$] = value$ sets the chat settings for obj$ to value$.
CurrentChatSettings[obj$, $$] =. resets the chat settings for obj$ to the default value.

* The value for obj$ can be any of the following:
| $FrontEnd          | persistent global scope |
| $FrontEndSession   | session global scope    |
| NotebookObject[$$] | notebook scope          |
| CellObject[$$]     | cell scope              |
* When setting chat settings without a key using CurrentChatSettings[obj$] = value$, \
the value$ must be an Association or Inherited.
* CurrentChatSettings[obj$, $$] =. is equivalent to CurrentChatSettings[obj$, $$] = Inherited.\
" ];

CurrentChatSettings[ ] := catchMine @
    If[ TrueQ[ $Notebooks || $CloudEvaluation ],
        CurrentChatSettings @ $FrontEnd,
        $defaultChatSettings
    ];

CurrentChatSettings[ key_String ] := catchMine @
    If[ TrueQ[ $Notebooks || $CloudEvaluation ],
        CurrentChatSettings[ $FrontEnd, key ],
        Lookup[ $defaultChatSettings, key, Inherited ]
    ];

(* desktop: immediately go to the top-level CellObject *)
CurrentChatSettings[ cell_CellObject ] /; !$CloudEvaluation := catchMine @
    currentChatSettings @ topParentCell @ cell;

CurrentChatSettings[ cell_CellObject ] := catchMine @
    With[ { parent = Quiet @ parentCell @ cell },
        If[ MatchQ[ parent, Except[ cell, _CellObject ] ],
            CurrentChatSettings @ parent,
            currentChatSettings @ cell
        ]
    ];

(* desktop: immediately go to the top-level CellObject *)
CurrentChatSettings[ cell_CellObject, key_String ] /; !$CloudEvaluation := catchMine @
    currentChatSettings[ topParentCell @ cell, key ];

CurrentChatSettings[ cell_CellObject, key_String ] := catchMine @
    With[ { parent = Quiet @ parentCell @ cell },
        If[ MatchQ[ parent, Except[ cell, _CellObject ] ],
            CurrentChatSettings[ parent, key ],
            currentChatSettings[ cell, key ]
        ]
    ];

CurrentChatSettings[ obj: _NotebookObject|_FrontEndObject|$FrontEndSession ] := catchMine @
    If[ TrueQ @ $Notebooks,
        currentChatSettings @ obj,
        $defaultChatSettings
    ];

CurrentChatSettings[ obj: _NotebookObject|_FrontEndObject|$FrontEndSession, key_String ] := catchMine @
    If[ TrueQ @ $Notebooks,
        currentChatSettings[ obj, key ],
        Lookup[ $defaultChatSettings, key, Inherited ]
    ];

CurrentChatSettings[ args___ ] :=
    catchMine @ throwFailure[ "InvalidArguments", CurrentChatSettings, HoldForm @ CurrentChatSettings @ args ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*UpValues*)
CurrentChatSettings /: HoldPattern @ Set[ CurrentChatSettings[ args___ ], value_ ] :=
    catchTop[ setCurrentChatSettings[ args, value ], CurrentChatSettings ];

CurrentChatSettings /: HoldPattern @ Unset[ CurrentChatSettings[ args___ ] ] :=
    catchTop[ unsetCurrentChatSettings @ args, CurrentChatSettings ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setCurrentChatSettings*)
setCurrentChatSettings // beginDefinition;
setCurrentChatSettings[ args___ ] /; $CloudEvaluation := setCurrentChatSettings0 @ args;
setCurrentChatSettings[ args___ ] := UsingFrontEnd @ setCurrentChatSettings0 @ args;
setCurrentChatSettings // endDefinition;


setCurrentChatSettings0 // beginDefinition;

(* Root settings: *)
setCurrentChatSettings0[ value: $$validRootSettingValue ] :=
    setCurrentChatSettings1[ $FrontEnd, value ];

setCurrentChatSettings0[ obj: $$feObj, value: $$validRootSettingValue ] :=
    setCurrentChatSettings1[ obj, value ];

(* Key settings: *)
setCurrentChatSettings0[ key_String? StringQ, value_ ] :=
    setCurrentChatSettings1[ $FrontEnd, key, value ];

setCurrentChatSettings0[ obj: $$feObj, key_String? StringQ, value_ ] :=
    setCurrentChatSettings1[ obj, key, value ];

(* Invalid scope: *)
setCurrentChatSettings0[ obj: Except[ $$feObj ], a__ ] := throwFailure[
    "InvalidFrontEndScope",
    obj,
    CurrentChatSettings,
    HoldForm @ setCurrentChatSettings0[ obj, a ]
];

(* Invalid key: *)
setCurrentChatSettings0[ obj: $$feObj, key_, value_ ] := throwFailure[
    "InvalidSettingsKey",
    key,
    CurrentChatSettings,
    HoldForm @ setCurrentChatSettings0[ obj, key, value ]
];

(* Invalid root settings: *)
setCurrentChatSettings0[ value: Except[ $$validRootSettingValue ] ] := throwFailure[
    "InvalidRootSettings",
    value,
    CurrentChatSettings,
    HoldForm @ setCurrentChatSettings0 @ value
];

setCurrentChatSettings0[ obj: $$feObj, value: Except[ $$validRootSettingValue ] ] := throwFailure[
    "InvalidRootSettings",
    value,
    CurrentChatSettings,
    HoldForm @ setCurrentChatSettings0 @ value
];

setCurrentChatSettings0 // endDefinition;


setCurrentChatSettings1 // beginDefinition;

setCurrentChatSettings1[ scope: $$feObj, Inherited ] := WithCleanup[
    If[ TrueQ @ $CloudEvaluation,
        setCurrentChatSettingsCloud[ scope, Inherited ],
        setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, Inherited ]
    ],
    (* Invalidate cache *)
    If[ AssociationQ @ $currentSettingsCache, $currentSettingsCache = <| |> ]
    (* Note: It may be more slightly more efficient to just invalidate for the given `scope`, but that would require
       also finding scopes that `scope` inherits from and invalidating those as well. This is much simpler. *)
];

setCurrentChatSettings1[ scope: $$feObj, value_ ] :=
    With[ { as = Association @ value },
        WithCleanup[
            If[ TrueQ @ $CloudEvaluation,
                setCurrentChatSettingsCloud[ scope, as ],
                setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, as ]
            ],
            (* Invalidate cache *)
            If[ AssociationQ @ $currentSettingsCache, $currentSettingsCache = <| |> ]
        ] /; AssociationQ @ as
    ];

setCurrentChatSettings1[ scope: $$feObj, key_String? StringQ, value_ ] := WithCleanup[
    If[ TrueQ @ $CloudEvaluation,
        setCurrentChatSettingsCloud[ scope, key, value ],
        setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings", key }, value ]
    ],
    (* Invalidate cache *)
    If[ AssociationQ @ $currentSettingsCache, $currentSettingsCache = <| |> ]
];

setCurrentChatSettings1 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setCurrentChatSettingsCloud*)
setCurrentChatSettingsCloud // beginDefinition;

setCurrentChatSettingsCloud[ scope: $$frontEndObject, value_ ] :=
    With[ { as = Association @ value },
        (
            setGlobalChatSettings @ as;
            setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, as ]
        ) /; AssociationQ @ as
    ];

setCurrentChatSettingsCloud[ scope: $$frontEndObject, Inherited ] := (
    setGlobalChatSettings @ Inherited;
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, Inherited ]
);

setCurrentChatSettingsCloud[ scope: $$frontEndObject, key_String? StringQ, value_ ] := (
    setGlobalChatSettings[ key, value ];
    Needs[ "GeneralUtilities`" -> None ];
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings", key }, value ];
    setCurrentValue[ scope, TaggingRules, GeneralUtilities`ToAssociations @ CurrentValue[ scope, TaggingRules ] ];
    value
);

setCurrentChatSettingsCloud[ scope: $$feObj, value_ ] :=
    With[ { as = Association @ value },
        (setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, as ]) /; AssociationQ @ as
    ];

setCurrentChatSettingsCloud[ scope: $$feObj, Inherited ] := (
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings" }, Inherited ]
);

setCurrentChatSettingsCloud[ scope: $$feObj, key_String? StringQ, value_ ] := (
    Needs[ "GeneralUtilities`" -> None ];
    setCurrentValue[ scope, { TaggingRules, "ChatNotebookSettings", key }, value ];
    setCurrentValue[ scope, TaggingRules, GeneralUtilities`ToAssociations @ CurrentValue[ scope, TaggingRules ] ];
    value
);

setCurrentChatSettingsCloud // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setGlobalChatSettings*)
setGlobalChatSettings // beginDefinition;

setGlobalChatSettings[ Inherited ] :=
    storeGlobalSettings @ <| |>;

setGlobalChatSettings[ settings_Association? AssociationQ ] :=
    storeGlobalSettings @ settings;

setGlobalChatSettings[ key_String? StringQ, Inherited ] := Enclose[
    Module[ { settings },
        settings = ConfirmBy[ getGlobalSettingsFile[ ], AssociationQ, "ReadSettings" ];
        KeyDropFrom[ settings, key ];
        ConfirmBy[ storeGlobalSettings @ settings, StringQ, "StoreSettings" ];
        $cachedGlobalSettings = settings;
        Inherited
    ],
    throwInternalFailure
];

setGlobalChatSettings[ key_String? StringQ, value_ ] := Enclose[
    Module[ { settings },
        settings = ConfirmBy[ getGlobalSettingsFile[ ], AssociationQ, "ReadSettings" ];
        settings[ key ] = value;
        ConfirmBy[ storeGlobalSettings @ settings, StringQ, "StoreSettings" ];
        $cachedGlobalSettings = settings;
        value
    ],
    throwInternalFailure
];

setGlobalChatSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getGlobalChatSettings*)
getGlobalChatSettings // beginDefinition;

getGlobalChatSettings[ ] :=
    mergeChatSettings @ Flatten @ { $defaultChatSettings, getGlobalSettingsFile[ ] };

getGlobalChatSettings[ key_String? StringQ ] :=
    getGlobalChatSettings[ getGlobalChatSettings[ ], key ];

getGlobalChatSettings[ settings_Association? AssociationQ, key_String? StringQ ] :=
    Lookup[ settings, key, Lookup[ $defaultChatSettings, key, Inherited ] ];

getGlobalChatSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getGlobalSettingsFile*)
getGlobalSettingsFile // beginDefinition;

getGlobalSettingsFile[ ] := Enclose[
    Module[ { file },
        file = ConfirmBy[ $globalSettingsFile, StringQ, "GlobalSettingsFile" ];
        $cachedGlobalSettings =
            If[ FileExistsQ @ file,
                ConfirmBy[ Developer`ReadWXFFile @ file, AssociationQ, "ReadSettings" ],
                <| |>
            ]
    ],
    Function[
        Quiet @ DeleteFile @ $globalSettingsFile;
        throwInternalFailure[ getGlobalSettingsFile[ ], ## ]
    ]
];

getGlobalSettingsFile // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*storeGlobalSettings*)
storeGlobalSettings // beginDefinition;

storeGlobalSettings[ settings_Association? AssociationQ ] := Enclose[
    Module[ { file },
        file = ConfirmBy[ $globalSettingsFile, StringQ, "GlobalSettingsFile" ];
        ConfirmBy[ Developer`WriteWXFFile[ file, settings ], StringQ, "StoreSettings" ];
        $cachedGlobalSettings = settings;
        file
    ],
    throwInternalFailure
];

storeGlobalSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$globalSettingsFile*)
$globalSettingsFile := Enclose[
    Module[ { dir },
        dir  = ConfirmBy[ $ResourceInstallationDirectory, StringQ, "ResourceInstallationDirectory" ];
        $globalSettingsFile = ConfirmBy[ FileNameJoin @ { dir, "GlobalChatSettings.wxf" }, StringQ, "File" ]
    ],
    throwInternalFailure
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*unsetCurrentChatSettings*)
unsetCurrentChatSettings // beginDefinition;

(* Root settings: *)
unsetCurrentChatSettings[ ] := unsetCurrentChatSettings0 @ $FrontEnd;
unsetCurrentChatSettings[ obj: $$feObj ] := unsetCurrentChatSettings0 @ obj;

(* Key settings: *)
unsetCurrentChatSettings[ key_? StringQ ] := unsetCurrentChatSettings0[ $FrontEnd, key ];
unsetCurrentChatSettings[ obj: $$feObj, key_? StringQ ] := unsetCurrentChatSettings0[ obj, key ];

(* Invalid scope: *)
unsetCurrentChatSettings[ obj: Except[ $$feObj ], a___ ] := throwFailure[
    "InvalidFrontEndScope",
    obj,
    CurrentChatSettings,
    HoldForm @ unsetCurrentChatSettings[ obj, a ]
];

(* Invalid key: *)
unsetCurrentChatSettings[ obj: $$feObj, key_ ] := throwFailure[
    "InvalidSettingsKey",
    key,
    CurrentChatSettings,
    HoldForm @ unsetCurrentChatSettings[ obj, key ]
];

unsetCurrentChatSettings // endDefinition;

unsetCurrentChatSettings0 // beginDefinition;
unsetCurrentChatSettings0[ obj: $$feObj ] := setCurrentChatSettings[ obj, Inherited ];
unsetCurrentChatSettings0[ obj: $$feObj, key_? StringQ ] := setCurrentChatSettings[ obj, key, Inherited ];
unsetCurrentChatSettings0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*unsetChatSettingsKeys*)
(* Removes several explicitly stored global settings at once with a single read and a single write,
   without writing any default values back as explicit settings. In the Cloud, this avoids a settings
   file round trip for each key. *)
unsetChatSettingsKeys // beginDefinition;
unsetChatSettingsKeys[ obj: $$frontEndObject, keys: { ___String } ] /; $CloudEvaluation := unsetChatSettingsKeys0[ obj, keys ];
unsetChatSettingsKeys[ obj: $$frontEndObject, keys: { ___String } ] := UsingFrontEnd @ unsetChatSettingsKeys0[ obj, keys ];
unsetChatSettingsKeys // endDefinition;


unsetChatSettingsKeys0 // beginDefinition;

unsetChatSettingsKeys0[ obj_, keys_ ] := Enclose[
    Module[ { stored, remaining },
        stored    = ConfirmBy[ storedChatSettings @ obj, AssociationQ, "StoredSettings" ];
        remaining = KeyDrop[ stored, keys ];
        If[ remaining =!= stored,
            setCurrentChatSettings1[ obj, If[ remaining === <| |>, Inherited, remaining ] ]
        ];
        remaining
    ],
    throwInternalFailure
];

unsetChatSettingsKeys0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*storedChatSettings*)
(* The global settings that are explicitly stored, without inherited or default values. *)
storedChatSettings // beginDefinition;

storedChatSettings[ $$frontEndObject ] /; $CloudEvaluation :=
    getGlobalSettingsFile[ ];

storedChatSettings[ obj: $$frontEndObject ] :=
    toStoredSettingsAssociation @ CurrentValue[ obj, { TaggingRules, "ChatNotebookSettings" } ];

storedChatSettings // endDefinition;


toStoredSettingsAssociation // beginDefinition;
toStoredSettingsAssociation[ as_Association? AssociationQ ] := as;
toStoredSettingsAssociation[ rules: { (_Rule|_RuleDelayed)... } ] := Association @ rules;
toStoredSettingsAssociation[ _ ] := <| |>;
toStoredSettingsAssociation // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*currentChatSettings*)
currentChatSettings // beginDefinition;

currentChatSettings[ obj: $$feObj ] := Enclose[
    Catch @ Module[ { cached, settings },
        cached = $currentSettingsCache @ obj;
        If[ AssociationQ @ cached, Throw @ cached ];
        settings = ConfirmMatch[ currentChatSettings0 @ obj, _Association? AssociationQ | _Missing, "Settings" ];
        If[ AssociationQ @ $currentSettingsCache && AssociationQ @ settings,
            $currentSettingsCache[ obj ] = settings
            ,
            settings
        ]
    ],
    throwInternalFailure
];

currentChatSettings[ obj: $$feObj, key_ ] := Enclose[
    Catch @ Module[ { cached, settings },
        cached = $currentSettingsCache @ obj;
        If[ AssociationQ @ cached && KeyExistsQ[ cached, key ], Throw @ cached @ key ];
        If[ AssociationQ @ $currentSettingsCache,
            settings = ConfirmMatch[ currentChatSettings @ obj, _Association? AssociationQ | _Missing, "Settings" ];
            If[ MissingQ @ settings, Throw @ Inherited ];
            Lookup[ settings, key, Inherited ]
            ,
            currentChatSettings0[ obj, key ]
        ]
    ],
    throwInternalFailure
];

currentChatSettings // endDefinition;


currentChatSettings0 // beginDefinition;

currentChatSettings0[ $$frontEndObject ] /; $CloudEvaluation :=
    getGlobalChatSettings[ ];

currentChatSettings0[ $$frontEndObject, key_String ] /; $CloudEvaluation :=
    getGlobalChatSettings[ key ];

currentChatSettings0[ obj: _NotebookObject|_FrontEndObject|$FrontEndSession ] := (
    verifyInheritance @ obj;
    currentChatSettings1 @ obj
);

currentChatSettings0[ obj: _NotebookObject|_FrontEndObject|$FrontEndSession, key_String ] := (
    verifyInheritance @ obj;
    currentChatSettings1[ obj, key ]
);

currentChatSettings0[ cell0_CellObject ] := Catch @ Enclose[
    Catch @ Module[ { cell, cellInfo, styles, nbo, delimiter, settings },

        (* 99% of the time we only care about top-level cells *)
        (* "Inline...Reference" cells are inline cells that contain TaggingRules, but they don't contain ChatNotebookSettings *)
        cell = ConfirmMatch[ topParentCell @ cell0, _CellObject, "ParentCell" ];
        cellInfo = ConfirmMatch[ cellInformation @ cell, _Association|_Missing, "CellInformation" ];
        If[ MissingQ @ cellInfo, Throw @ Missing[ "NotAvailable" ] ];

        verifyInheritance @ cell;

        If[ cellInfo[ "ChatNotebookSettings", "ChatDelimiter" ], Throw @ currentChatSettings1 @ cell ];

        styles = ConfirmMatch[ Flatten @ List @ Lookup[ cellInfo, "Style" ], { ___String } ];

        (*
            The sidebar Assistant has no chat delimiter.
            However, its cell acts as a "notebook" in terms of chat-setting inheritance.
            Set the local variable 'delimiter' to be the sidebar CellObject. *)
        Which[
            MemberQ[ styles, "NotebookAssistant`Sidebar`NotebookAssistantSidebarCell" ],
                Throw @ currentChatSettings1 @ cell,
            MemberQ[ styles, "NotebookAssistant`Sidebar`ScrollingContentCell" | "NotebookAssistant`Sidebar`DockedCell" | "NotebookAssistant`Sidebar`SubDockedCell" ],
                Throw @ currentChatSettings1 @ ParentCell @ cell,
            (* ChatOutput may be an inline cell w.r.t. dynamic output text so its depth is not known apriori. *)
            MemberQ[ styles, "NotebookAssistant`Sidebar`ChatInput" | "NotebookAssistant`Sidebar`ChatOutput" ],
                delimiter = ConfirmMatch[ Last[ ParentCell[ cell, All ], Missing[ "NotAvailable" ] ], _CellObject|_Missing, "SidebarCellChatSettings" ],
            True,
                nbo = ConfirmMatch[ parentNotebook @ cell, _NotebookObject, "ParentNotebook" ];
                delimiter = ConfirmMatch[ getPrecedingDelimiter[ cell, nbo ], _CellObject|_Missing, "Delimiter" ]
        ];

        settings = Select[
            Map[ Association,
                 Flatten @ {
                    absoluteCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings" } ],
                    CurrentValue[ DeleteMissing @ { delimiter, cell }, { TaggingRules, "ChatNotebookSettings" } ]
                 }
            ],
            AssociationQ
        ];

        ConfirmBy[
            mergeChatSettings @ Flatten @ { $defaultChatSettings, $cachedGlobalSettings, settings },
            AssociationQ,
            "CombinedSettings"
        ]
    ],
    throwInternalFailure
];


currentChatSettings0[ cell0_CellObject, key_String ] := Catch @ Enclose[
    Catch @ Module[ { cell, cellInfo, styles, nbo, cells, delimiter, values },

        (* 99% of the time we only care about top-level cells *)
        (* "Inline...Reference" cells are inline cells that contain TaggingRules, but they don't contain ChatNotebookSettings *)
        cell = ConfirmMatch[ topParentCell @ cell0, _CellObject, "ParentCell" ];
        cellInfo = ConfirmMatch[ cellInformation @ cell, _Association|_Missing, "CellInformation" ];
        If[ MissingQ @ cellInfo, Throw @ Missing[ "NotAvailable" ] ];

        verifyInheritance @ cell;

        If[ cellInfo[ "ChatNotebookSettings", "ChatDelimiter" ], Throw @ currentChatSettings1[ cell, key ] ];

        styles = ConfirmMatch[ Flatten @ List @ Lookup[ cellInfo, "Style" ], { ___String } ];

        (*
            The sidebar Assistant has no chat delimiter.
            However, its cell acts as a "notebook" in terms of chat-setting inheritance.
            Set the local variable 'delimiter' to be the sidebar CellObject. *)
        Which[
            MemberQ[ styles, "NotebookAssistant`Sidebar`NotebookAssistantSidebarCell" ],
                Throw @ currentChatSettings1[ cell, key ],
            MemberQ[ styles, "NotebookAssistant`Sidebar`ScrollingContentCell" | "NotebookAssistant`Sidebar`DockedCell" | "NotebookAssistant`Sidebar`SubDockedCell" ],
                Throw @ currentChatSettings1[ ParentCell @ cell, key ],
            (* ChatOutput may be an inline cell w.r.t. dynamic output text so its depth is not known apriori. *)
            MemberQ[ styles, "NotebookAssistant`Sidebar`ChatInput" | "NotebookAssistant`Sidebar`ChatOutput" ],
                delimiter = ConfirmMatch[ Last[ ParentCell[ cell, All ], Missing[ "NotAvailable" ] ], _CellObject|_Missing, "SidebarCellChatSettings" ],
            True,
                nbo = ConfirmMatch[ parentNotebook @ cell, _NotebookObject, "ParentNotebook" ];
                cells = ConfirmMatch[ Cells @ nbo, { __CellObject }, "ChatCells" ];

                (* There are apparently temporary mystery cells that get created that aren't in the root cell list which are
                   then immediately removed. These inherit the style specified by `DefaultNewCellStyle`. In chat-driven
                   notebooks, this is set to "ChatInput", which has a dynamic cell dingbat that needs to resolve
                   `currentChatSettings`. In this case, we have special behavior here to prevent a failure. Since that new
                   temporary cell doesn't get displayed anyway, we don't need to actually resolve the chat settings for it,
                   so we just return a default value instead. Yes, this is an ugly hack.
                *)
                If[ And[ MemberQ[ styles, $$chatInputStyle ], (*It's a "ChatInput" cell*)
                         ! MemberQ[ cells, cell ], (*It's not in the list of cells*)
                         MatchQ[ CurrentValue[ nbo, DefaultNewCellStyle ], $$chatInputStyle ] (*Due to DefaultNewCellStyle*)
                    ],
                    Throw @ Lookup[ $cachedGlobalSettings, key, Lookup[ $defaultChatSettings, key, Inherited ] ]
                ];

                delimiter = ConfirmMatch[ getPrecedingDelimiter[ cell, nbo, cells ], _CellObject|_Missing, "Delimiter" ]
        ];

        values = CurrentValue[ DeleteMissing @ { cell, delimiter }, { TaggingRules, "ChatNotebookSettings", key } ];

        (* TODO: this should also use `mergeChatSettings` in case the values are associations *)
        FirstCase[
            values,
            Except[ Inherited ],
            Replace[
                absoluteCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", key } ],
                Inherited :> Lookup[ $cachedGlobalSettings, key, Lookup[ $defaultChatSettings, key, Inherited ] ]
            ]
        ]
    ],
    throwInternalFailure
];

currentChatSettings0 // endDefinition;


currentChatSettings1 // beginDefinition;

currentChatSettings1[ obj: _CellObject|_NotebookObject|_FrontEndObject|$FrontEndSession ] :=
    mergeChatSettings @ Map[
        evaluateSettings,
        {
            $defaultChatSettings,
            $cachedGlobalSettings,
            Replace[
                Association @ absoluteCurrentValue[ obj, { TaggingRules, "ChatNotebookSettings" } ],
                Except[ _? AssociationQ ] :> <| |>
            ]
        }
    ];

currentChatSettings1[ obj: _CellObject|_NotebookObject|_FrontEndObject|$FrontEndSession, key_String ] := Replace[
    absoluteCurrentValue[ obj, { TaggingRules, "ChatNotebookSettings", key } ],
    Inherited :> Lookup[ $cachedGlobalSettings, key, Lookup[ $defaultChatSettings, key, Inherited ] ]
];

currentChatSettings1 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*currentChatContainerSetting*)
(*
    A cheaper alternative to `currentChatSettings[ cell, key ]` for settings that are only ever set on the chat
    container, i.e. the notebook (or its stylesheet) or the notebook assistant sidebar cell, such as "WorkspaceChat"
    and "SidebarChat". It takes a few front end calls regardless of notebook size, since it does not look for a
    preceding chat delimiter (which needs `Cells @ nbo` and an `AbsoluteCurrentValue` over every preceding cell).

    The cell is expected to be a top-level cell as given by `topParentCell`. For such cells, the result is the same as
    `currentChatSettings[ cell, key ]` unless a chat delimiter cell sets `key` explicitly.
*)
currentChatContainerSetting // beginDefinition;

currentChatContainerSetting[ cell_CellObject, key_String ] :=
    currentChatContainerSetting[ cell, key, ParentCell[ cell, All ] ];

(* Sidebar chat cells are nested in the sidebar cell, which acts as the notebook for chat settings: *)
currentChatContainerSetting[ cell_CellObject, key_String, { ___CellObject, sidebar_CellObject } ] :=
    FirstCase[
        CurrentValue[ { cell, sidebar }, { TaggingRules, "ChatNotebookSettings", key } ],
        Except[ Inherited ],
        currentChatSettings1[ cell, key ]
    ];

currentChatContainerSetting[ cell_CellObject, key_String, _ ] :=
    currentChatSettings1[ cell, key ];

currentChatContainerSetting // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*absoluteCurrentValue*)
absoluteCurrentValue // beginDefinition;

(* Workaround for AbsoluteCurrentValue not properly inheriting TaggingRules in cloud notebooks: *)
absoluteCurrentValue[ cell_CellObject, { TaggingRules, "ChatNotebookSettings" } ] /; $cloudInheritanceFix :=
    mergeChatSettings @ {
        Replace[
            Association @ AbsoluteCurrentValue[ parentNotebook @ cell, { TaggingRules, "ChatNotebookSettings" } ],
            Except[ _? AssociationQ ] -> <| |>
        ],
        Replace[
            Association @ AbsoluteCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings" } ],
            Except[ _? AssociationQ ] -> <| |>
        ]
    };

absoluteCurrentValue[ cell_CellObject, { TaggingRules, "ChatNotebookSettings", key_ } ] /; $cloudInheritanceFix :=
    Replace[
        AbsoluteCurrentValue[ cell, { TaggingRules, "ChatNotebookSettings", key } ],
        Inherited :> AbsoluteCurrentValue[ parentNotebook @ cell, { TaggingRules, "ChatNotebookSettings", key } ]
    ];

absoluteCurrentValue[ args___ ] :=
    AbsoluteCurrentValue @ args;

absoluteCurrentValue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*mergeChatSettings*)
mergeChatSettings // beginDefinition;

mergeChatSettings[ a_List ] := Replace[
    cachedMergedChatSettings @ a,
    _cachedMergedChatSettings :> cacheMergedChatSettings[ a, mergeChatSettings0 @ a //. $mergeSettingsDispatch ]
];

mergeChatSettings // endDefinition;

mergeChatSettings0 // beginDefinition;
mergeChatSettings0[ { a___, (Inherited|ParentList).., b___ } ] := mergeChatSettings0 @ { a, b };
mergeChatSettings0[ { a___, { b___ }, { c___, ParentList, d___ } } ] := mergeChatSettings0 @ { a, { c, b, d } };
mergeChatSettings0[ { a___, b: Except[ $$unspecified ], { c___, ParentList, d___ } } ] := mergeChatSettings0 @ { a, { c, b, d } };
mergeChatSettings0[ { a_? AssociationQ, b__? AssociationQ } ] := DeleteMissing @ Merge[ { a, b }, mergeChatSettings0 ];
mergeChatSettings0[ { a___, Except[ _? AssociationQ ].., b__? AssociationQ } ] := mergeChatSettings0 @ { a, b };
mergeChatSettings0[ { __, e: Except[ _? AssociationQ ] } ] := e;
mergeChatSettings0[ { e_ } ] := e;
mergeChatSettings0[ { } ] := Missing[ ];
mergeChatSettings0 // endDefinition;


$mergeSettingsDispatch := $mergeSettingsDispatch = Dispatch @ Flatten @ {
    DownValues @ mergeChatSettings0,
    HoldPattern @ Merge[ { a___, b_, b_, c___ }, mergeChatSettings0 ] :> Merge[ { a, b, c }, mergeChatSettings0 ],
    HoldPattern @ Merge[ { a_ }, mergeChatSettings0 ] :> a
};

(* TODO: need to apply special merging/inheritance for things like "Prompts" *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cacheMergedChatSettings*)
cacheMergedChatSettings // beginDefinition;

(*
    Results are stored as DownValues of `cachedMergedChatSettings`, since that's faster to look up than an Association.
    Each chat brings new inputs (e.g. a new ConversationUUID), so the cache starts over whenever it gets too large.
*)
cacheMergedChatSettings[ key_List, merged_ ] := (
    If[ ++$mergedChatSettingsCacheSize > $maxMergedChatSettingsCacheSize,
        Clear @ cachedMergedChatSettings;
        $mergedChatSettingsCacheSize = 1
    ];
    cachedMergedChatSettings[ key ] = merged
);

cacheMergedChatSettings // endDefinition;

(* Start empty whenever this file is loaded, like the previous memo in mergeChatSettings's own definitions: *)
Clear @ cachedMergedChatSettings;
$mergedChatSettingsCacheSize    = 0;
$maxMergedChatSettingsCacheSize = 500;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getPrecedingDelimiter*)
getPrecedingDelimiter // beginDefinition;

getPrecedingDelimiter[ cell_CellObject ] :=
    getPrecedingDelimiter[ cell, parentNotebook @ cell ];

getPrecedingDelimiter[ cell_CellObject, nbo_NotebookObject ] :=
    getPrecedingDelimiter[ cell, nbo, Cells @ nbo ];

getPrecedingDelimiter[ cell_CellObject, nbo_, { before0___CellObject, cell_, ___ } ] :=
    Module[ { before, delimiterTest, pos },
        before = Reverse @ { before0 };
        delimiterTest = AbsoluteCurrentValue[ before, { TaggingRules, "ChatNotebookSettings", "ChatDelimiter" } ];
        pos = FirstPosition[ delimiterTest, True ];
        If[ MissingQ @ pos, Missing[ "NotAvailable" ], Extract[ before, pos ] ]
    ];

getPrecedingDelimiter[ cell_CellObject, nbo_, cells: { ___CellObject } ] /; ! MemberQ[ cells, cell ] :=
    Missing[ "NotAvailable" ];

getPrecedingDelimiter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*verifyInheritance*)
verifyInheritance // beginDefinition;
verifyInheritance[ obj_ ] /; $SynchronousEvaluation || $CloudEvaluation := True;
verifyInheritance[ obj_? inheritingQ ] := True;
verifyInheritance[ obj: $$feObj ] := With[ { verified = verifyInheritance0 @ obj }, inheritingQ @ obj ];
verifyInheritance // endDefinition;


verifyInheritance0 // beginDefinition;

(* Repair tagging rules at top-level and set the inheritance flag: *)
verifyInheritance0[ fe_FrontEndObject ] := Enclose[
    Module[ { tags },

        tags = ConfirmMatch[
            trToAssociations @ CurrentValue[ fe, TaggingRules ],
            _? AssociationQ | Inherited,
            "Tags"
        ];

        setCurrentValue[ fe, TaggingRules, tags ];
        setCurrentValue[ fe, { TaggingRules, "ChatNotebookSettings", "InheritanceTest" }, True ];

        ConfirmBy[ CurrentValue[ fe, TaggingRules ], AssociationQ, "Verify" ]
    ],
    throwInternalFailure[ verifyInheritance0 @ fe, ## ] &
];

(* Otherwise, recurse upwards repairing tagging rules: *)
verifyInheritance0[ obj: Except[ _FrontEndObject, $$feObj ] ] :=
    Module[ { parent, tags },
        parent = feParentObject @ obj;
        tags   = verifyInheritance0 @ parent;
        repairTaggingRules[ obj, tags ]
    ];

verifyInheritance0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inheritingQ*)
inheritingQ // beginDefinition;

inheritingQ[ obj: $$feObj ] :=
    TrueQ @ Replace[
        AbsoluteCurrentValue[ obj, { TaggingRules, "ChatNotebookSettings", "InheritanceTest" } ],
        $Failed -> True
    ];

inheritingQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*repairTaggingRules*)
repairTaggingRules // beginDefinition;

repairTaggingRules[ box_BoxObject, parentTags_Association? AssociationQ ] := parentTags;

repairTaggingRules[ obj: $$feObj, parentTags_Association? AssociationQ ] := Enclose[
    Module[ { tags, keep },

        tags = ConfirmMatch[
            trToAssociations @ CurrentValue[ obj, TaggingRules ],
            _? AssociationQ | Inherited,
            "Tags"
        ];

        keep = ConfirmMatch[
            associationComplement[ tags, parentTags ],
            _? AssociationQ | Inherited,
            "Complement"
        ];

        If[ keep[ "ChatNotebookSettings", "InheritanceTest" ],
            keep[ "ChatNotebookSettings", "InheritanceTest" ] =.
        ];

        If[ keep === <| |>,
            setCurrentValue[ obj, TaggingRules, Inherited ],
            setCurrentValue[ obj, TaggingRules, keep ]
        ]
    ],
    throwInternalFailure[ repairTaggingRules[ obj, parentTags ], ## ] &
];

repairTaggingRules // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*trToAssociations*)
trToAssociations // beginDefinition;
trToAssociations[ expr_ ] := Replace[ trToAssociations0 @ expr, { } | <| |> -> Inherited ];
trToAssociations // endDefinition;

trToAssociations0 // beginDefinition;

trToAssociations0[ as_Association? AssociationQ ] :=
    Replace[
        DeleteCases[ trToAssociations /@ as /. HoldPattern @ trToAssociations[ expr_ ] :> expr, <| |> | Inherited ],
        <| |> -> Inherited
    ];

trToAssociations0[ { rules: (Rule|RuleDelayed)[ _, _ ].. } ] :=
    trToAssociations0 @ Association @ rules;

trToAssociations0[ expr_ ] :=
    expr;

trToAssociations0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*associationComplement*)
associationComplement // beginDefinition;

associationComplement[ as1_? AssociationQ, as2_? AssociationQ ] :=
    Module[ { complement, common },
        complement = Complement[ as1, as2 ];
        common     = Intersection[ Keys @ complement, Keys @ as2 ];
        Scan[ Function[ complement[ # ] = associationComplement[ as1[ # ], as2[ # ] ] ], common ];
        complement
    ];

associationComplement[ as1: { (Rule|RuleDelayed)[ _, _ ]... }, as2_ ] :=
    associationComplement[ Association @ as1, as2 ];

associationComplement[ as1_, as2: { (Rule|RuleDelayed)[ _, _ ]... } ] :=
    associationComplement[ as1, Association @ as2 ];

associationComplement[ as_, _ ] := as;

associationComplement // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $mergeSettingsDispatch;
];

(* :!CodeAnalysis::EndBlock:: *)

End[ ];
EndPackage[ ];
