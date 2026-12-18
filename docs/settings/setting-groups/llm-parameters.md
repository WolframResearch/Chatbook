# LLM Parameter Settings

## `"Temperature"`

Higher values produce more varied output; lower values produce more deterministic output.

### Resolution

When `Automatic`, resolved via `$modelAutoSettings` lookup (no custom `resolveAutoSetting0` handler exists). The global auto default is `0.7` (`$modelAutoSettings[Automatic, Automatic]`).

### Model-Specific Overrides

- **`Missing["NotSupported"]`**: GPT-5 (family-level via `$modelAutoSettings[Automatic, "GPT5"]`, inherited by GPT-5.1/GPT-5.2), O4-Mini, Claude Opus 4.7+, Claude 5
- All other models inherit the global default of `0.7`.

### Accepted Values

Numeric values in the range `0` to `2` (declared as `Restricted["Number", {0, 2}]` in `ChatPreferences.wl`).

### Implementation

**LLMServices path:** Included in `$llmConfigPassedKeys` (`SendChat.wl`), so it is passed through `LLMConfiguration` to the LLM service. When `Automatic`, the resolved value (either `0.7` or `Missing["NotSupported"]`) is what gets passed. `Missing` values are stripped by `DeleteMissing` in `makeLLMConfiguration`, and unsupported parameters are dropped by `dropModelUnsupportedParameters` (which checks `autoModelSetting` for `Missing["NotSupported"]`).

**Legacy path:** In `makeHTTPRequest` (`SendChat.wl`), the value is looked up via `Lookup[settings, "Temperature", 0.7]` and passed to the OpenAI API as the `"temperature"` field. Values of `Automatic` or `Missing` are stripped via `DeleteCases`.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Exposed in two places:

- `makeTemperatureInput` (`PreferencesContent.wl`): numeric input field under the "Notebooks" section.
- `makeTemperatureSlider` (`UI.wl`): slider (range `0` to `2`, step `0.01`) with a "Choose automatically" checkbox in the advanced settings UI. When auto is selected, the value is set to `Inherited`.

## `"FrequencyPenalty"`

Reduces repetition. Default is a fixed numeric value (`0.1`), not `Automatic`.

### Implementation

Only used in the legacy (non-LLMServices) HTTP request path: in `makeHTTPRequest` (`SendChat.wl`), the value is looked up via `Lookup[settings, "FrequencyPenalty", 0.1]` and passed to the OpenAI API as the `"frequency_penalty"` field. Values of `Automatic` or `Missing` are stripped via `DeleteCases`.

Not included in `$llmConfigPassedKeys`, so it is **not** passed through `LLMConfiguration` when using the LLMServices framework.

### Integration Points

- **Model-specific overrides**: None in `$modelAutoSettings`.
- **Dependencies**: None.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"PresencePenalty"`

Encourages the model to introduce new topics by penalizing tokens that have already appeared.

### Resolution

When `Automatic`, resolved via `$modelAutoSettings` lookup (no custom `resolveAutoSetting0` handler exists). The global auto default is `0.1` (`$modelAutoSettings[Automatic, Automatic]`).

### Model-Specific Overrides

- **`Missing["NotSupported"]`**: Google Gemini (service-level default via `$modelAutoSettings["GoogleGemini", Automatic]`), GPT-5 (family-level via `$modelAutoSettings[Automatic, "GPT5"]`), O4-Mini
- All other models inherit the global default of `0.1`.

### Implementation

**LLMServices path:** Included in `$llmConfigPassedKeys` (`SendChat.wl`), so it is passed through `LLMConfiguration` to the LLM service. When `Automatic`, the resolved value (either `0.1` or `Missing["NotSupported"]`) is what gets passed. `Missing` values are stripped by `DeleteCases` in `makeLLMConfiguration`.

**Legacy path:** In `makeHTTPRequest` (`SendChat.wl`), the value is looked up via `Lookup[settings, "PresencePenalty", 0.1]` and passed to the OpenAI API as the `"presence_penalty"` field. Values of `Automatic` or `Missing` are stripped via `DeleteCases`.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Not exposed in the preferences UI.

## `"TopP"`

A value of `1` considers all tokens; lower values restrict sampling to the smallest set of tokens whose cumulative probability exceeds the threshold, reducing diversity. Default is a fixed numeric value (`1`), not `Automatic`.

### Implementation

Only used in the legacy (non-LLMServices) HTTP request path: in `makeHTTPRequest` (`SendChat.wl`), the value is looked up via `Lookup[settings, "TopP", 1]` and passed to the OpenAI API as the `"top_p"` field. Values of `Automatic` or `Missing` are stripped via `DeleteCases`.

Not included in `$llmConfigPassedKeys`, so it is **not** passed through `LLMConfiguration` when using the LLMServices framework.

### Integration Points

- **Model-specific overrides**: None in `$modelAutoSettings`.
- **Dependencies**: None.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Not exposed in the preferences UI or the ChatPreferences tool.

## `"MaxTokens"`

Controls the maximum number of tokens the LLM may generate in its response (output token limit). Distinct from `"MaxContextTokens"`, which controls the input context window size.

### Resolution

When `Automatic`, resolved by `autoMaxTokens` (`Settings.wl`), which looks up the model name in `$maxTokensTable`. Only two legacy models have explicit entries: `"gpt-4-vision-preview"` and `"gpt-4-1106-preview"` (both `4096`). Claude Opus 4.7+ and Claude 5 resolve to `64000` via `$modelAutoSettings`, since thinking counts toward this limit. All other models resolve to `Automatic`, deferring to the LLM service's own default output limit.

### Implementation

**LLMServices path:** The resolved value is passed through `LLMConfiguration` via `$llmConfigPassedKeys` (`SendChat.wl`). When `Automatic`, the underlying `LLMConfiguration`/service determines the appropriate limit.

**Legacy path:** In `makeHTTPRequest` (`SendChat.wl`), the value is placed in the JSON request body as `"max_tokens"`. If `Automatic`, it is stripped by `DeleteCases[..., Automatic|_Missing]`, allowing the API's own default to apply.

### Integration Points

- **Dependencies**: Depends on `"Model"` (declared in `$autoSettingKeyDependencies`).
- **Model-specific overrides**: `64000` for the `"ClaudeOpus47Plus"` and `"Claude5"` families in `$modelAutoSettings`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations. No persona-level overrides exist.

### Preferences UI

Not exposed in the preferences UI.

## `"MaxContextTokens"`

Maximum token capacity of the context window, used internally for token budgeting and context management. Not passed to the LLM service.

### Resolution

When `Automatic`, resolved by `autoMaxContextTokens` (`Settings.wl`), which dispatches based on the model's service and name:

- **Ollama**: Context length is queried dynamically via `ServiceExecute[service, "ModelContextLength", ...]` and cached.
- **LLMKit**: Value is capped at `2^16` (65,536).
- **Other services**: Resolution first checks `$modelAutoSettings` for an exact model match, then falls back to `autoMaxContextTokens0`, which pattern-matches against tokenized model name components (e.g., `{"claude", "3", ...}` -> `200000`, `{"gpt", "4o", ...}` -> `131072`, `{"gemini", ..., "pro", ...}` -> `30720`).
- **Fallback**: Unrecognized models default to `2^12` (4,096).

### Model-Specific Overrides

| Model | Value |
| ----- | ----- |
| Claude 3/4 | `200000` |
| Claude Opus 4.7+, Claude 5 | `1000000` |
| GPT-4o | `128000` |
| Gemini 2+, GPT-4.1 | `1047576` |
| GPT-5 | `400000` |
| O1-Mini | `64000` (halved for reasoning token headroom) |
| O1, O3, O3-Mini, O4-Mini | `100000` |

### Token Budgeting

Chatbook estimates the tokens in each outgoing request after assembling the system prompt, generated prompts and history. The check runs on the initial request and again after tool calls, including batched tool results. The working window is the smaller of `"MaxContextTokens"` and the budget from [`"TokenBudgetMultiplier"`](#tokenbudgetmultiplier). An unlimited window skips compaction.

### Context compaction

Chatbook reserves 15% of the working window, up to 16,384 tokens, for the reply, tool definitions and estimation error. When the request crosses this threshold, the output cell shows **Compacting conversation history** while Chatbook asks the configured chat model for a handoff. This extra request uses the chat's authentication, has no tools, and can incur provider charges. It asks for the user's goals, constraints, decisions, progress, tool results and outstanding work. The transcript is text only and may be shortened to fit.

Chatbook keeps the system prompt, latest user input and recent complete exchanges. It keeps the original notebook snapshot and its images together when they fit with the question. During a long tool loop, completed calls can be summarized while the live request and result stay paired. If that pair alone is too large, the summary covers both. Generated context can be dropped and an oversized current input shortened when even the current turn exceeds the available space.

The summary targets at most one eighth of the input budget or 4,096 tokens, whichever is smaller. Chatbook keeps up to 64 summaries in memory, keyed by model, budget and the exact turns covered. A later compaction incorporates the previous summary. Editing a covered turn invalidates its summary. The original notebook and saved conversation retain the full history.

A failed or timed-out summary request falls back to clearly labeled excerpts. Standalone prompt construction, legacy HTTP requests and chats with a custom `"ChatSubmit"` function use excerpts to avoid making an independent provider request. See `ContextCompaction.wl` and [prompt caching](prompting.md#promptcacheoptimization).

### Dependent Settings

- [`"MaxCellStringLength"`](chat-behavior.md#maxcellstringlength) depends on the context window and prompt caching.
- `"MaxOutputCellStringLength"` in turn depends on the resolved `"MaxCellStringLength"`.

### Chat Mode Overrides

- **Context mode**: Scales to 25% via `$notebookContextLimitScale` (`ChatModes/Context.wl`).
- **NotebookAssistance mode**: Fixed at `2^18` (262,144). The notebook context doesn't grow with it: in a chat, it is serialized with its own token budget of `2^15` (`$maxNotebookContextTokens` in `ChatModes/Context.wl`), and `NotebookReader` pages and the selection read of `ReadCells` are limited as if `MaxContextTokens` was `2^15`. Chat notebooks opened from the Notebook Assistant ("Open as chatbook") don't keep this value.
- **ContentSuggestions mode**: Per content type (`2^12` for WL/Text, `2^15` for Notebook).

Also used by `modelContextStringLimit` (`LLMUtilities.wl`), which converts to a character limit via `tokens * 2` (with fallback to 8,000).

### Integration Points

- **Dependencies**: Depends on `"Authentication"` and `"Model"` (declared in `$autoSettingKeyDependencies`).
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally by Chatbook for context management).
- **Notebook conversion**: Listed in `$popOutSettings` (`ConvertChatNotebook.wl`) as one of four settings shown during chat notebook conversion.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"Reasoning"`

Controls the reasoning/thinking effort level for models that support extended thinking.

### Resolution

When `Automatic`, resolved via `$modelAutoSettings` lookup (no custom `resolveAutoSetting0` handler exists). No global auto default exists in `$modelAutoSettings[Automatic, Automatic]`, so for most models `Automatic` is left as-is and stripped by `DeleteMissing` in `makeLLMConfiguration`.

### Model-Specific Overrides

- **GPT-5**: Resolves to `"Minimal"`.
- **GPT-5.1 through GPT-5.6** (including the `"GPT54Plus"` family): Resolves to `"None"`.
- **GPT-5.3 Chat**: Resolves to `"Medium"` (it doesn't accept `"None"`).
- **GPT-6 and later** (the `"GPT6Plus"` family): Resolves to `"Medium"`. Several of these models don't accept `"None"` (gpt-6.1-sol, gpt-6.2-sol and the "astra" models; their lowest effort is `"Low"`), and none accepts `"Minimal"`. The three that can turn reasoning off (gpt-6-sol, gpt-6-luna, gpt-6.1-terra) are in the `"GPT54Plus"` family and resolve to `"None"`.
- **xAI Grok 3**: `False`; **Grok 4**: `Missing["NotSupported"]`.
- **OpenRouter DeepSeek Flash and Kimi K2.5**: `<| "effort" -> "none" |>`.

When the `"Responses"` request method is used, plain effort levels are expanded to request reasoning summaries. See [`"RequestMethod"`](model-and-service.md#requestmethod).

### Implementation

Included in `$llmConfigPassedKeys` (`SendChat.wl`), so it is passed through `LLMConfiguration` to the LLM service. `Missing` values are stripped by `DeleteMissing` in `makeLLMConfiguration`, and unsupported parameters are dropped by `dropModelUnsupportedParameters`. Not used in the legacy HTTP request path.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Not exposed in the preferences UI.

## `"RefusalFallbackModel"`

Name of the model (on the same service) that a request is retried on when it is refused for cybersecurity reasons.

Anthropic's safety classifiers can decline a request with a normal response whose stop reason is `"refusal"`. When the refusal category is `"cyber"`, the same messages are resubmitted to this model, and the rest of that chat request (including any tool calls that follow) stays on it. Partial output from the refused response is discarded. The fallback model does not fall back again if it also refuses, and the next chat input starts on the selected model again.

Refusals in other categories are not retried. They write a notice to the output instead.

Set this to `None` to disable the retry.

### Resolution

When `Automatic`, resolved via `$modelAutoSettings` lookup. Models without an override don't fall back.

### Model-Specific Overrides

- **Claude Fable 5, Claude Fable 5.1, Claude Fable 5.2, Claude Opus 5, Claude Opus 5.5**: `"claude-opus-4-8"`.

## `"StopTokens"`

Stop sequences that signal the LLM to stop generating.

### Resolution

When `Automatic`, resolved by `autoStopTokens` (`Settings.wl`), which computes the stop token list based on `"ToolMethod"`, `"ToolCallExamplePromptStyle"`, and `$AutomaticAssistance`. This happens at the end of `resolveAutoSettings0`, after `"ToolMethod"` is resolved. Explicitly given values (e.g. `{ "STOP" }` or `None`) are kept as-is and replace the automatic stop tokens entirely.

`autoStopTokens` returns `Missing["NotSupported"]` if `stopTokensSupportedQ` (`Settings.wl`) gives `False`, which is the case when:

1. The value is already `Missing["NotSupported"]` (from model-specific settings).
2. `"RequestMethod"` is `"Responses"` (the responses endpoint does not support stop tokens).
3. The model's auto settings mark `"StopTokens"` as `Missing["NotSupported"]` (checked directly, since explicitly given values are kept in the settings).

Otherwise, it returns the stop tokens computed by `chooseStopTokens`:
   - If `"ToolsEnabled"` is `False`, returns `{ "[INFO]" }` when `$AutomaticAssistance` is `True`, otherwise `None`.
   - Otherwise, combines results from `methodStopTokens` and `styleStopTokens`, plus `"[INFO]"` if `$AutomaticAssistance` is enabled, deduplicating and returning `None` if empty.

`chooseStopTokens` gives the stop tokens the settings call for regardless of model support, so it is also used to determine which stop tokens to emulate client-side (see [Client-Side Emulation](#client-side-emulation)).

**`methodStopTokens`** dispatches on `"ToolMethod"`:

| ToolMethod | Stop Tokens |
| ---------- | ----------- |
| `"Simple"` | `{ "\n/exec", <EndToken> }` |
| `"Service"` | `{ <EndToken> }` |
| `"Textual"` / `"JSON"` | `{ "ENDTOOLCALL", <EndToken> }` |
| Other | `{ "ENDTOOLCALL", "\n/exec", <EndToken> }` |

Non-string values like `None` are filtered out via `Select[..., StringQ]`.

**`styleStopTokens`** dispatches on `"ToolCallExamplePromptStyle"`:

| Style | Stop Tokens |
| ----- | ----------- |
| `"Phi"` | `{ "<\|user\|>", "<\|assistant\|>" }` |
| `"Llama"` | `{ "<\|start_header_id\|>" }` |
| `"Gemma"` | `{ "<start_of_turn>" }` |
| `"Nemotron"` | `{ "<extra_id_0>", "<extra_id_1>" }` |
| `"DeepSeekCoder"` | `{ "<\:ff5cbegin\:2581of\:2581sentence\:ff5c>" }` |
| Other / `None` | `{ }` |

### Model-Specific Overrides

- **`Missing["NotSupported"]`**: GPT-5/GPT-5.1/GPT-5.2 (family-level), O3, O4-Mini

### Accepted Values

`Automatic`, `None`, `{ }`, `{ __String }` (list of strings), or `_Missing`.

### Implementation

**LLMServices path:** `makeStopTokens` is called explicitly and passed as `"StopTokens"` in the `LLMConfiguration`. It gives `Missing[]` for explicitly given stop tokens when `stopTokensSupportedQ` is `False`, so they're never sent to a model or endpoint that doesn't support them (they are emulated instead). `Missing` values are removed by `DeleteMissing`. Note: `"StopTokens"` is **not** in `$llmConfigPassedKeys` — it is handled separately via explicit `makeStopTokens` calls in both `makeLLMConfiguration` branches.

**Legacy path:** In `makeHTTPRequest` (`SendChat.wl`), `makeStopTokens` converts the resolved value to an API-ready format: `None|{ }|_Missing` -> `Missing[]` (stripped from request), `{ __String }` -> passed as-is to the `"stop"` field.

**Post-response cleanup:** `trimStopTokens` (`SendChat.wl`) removes any stop token found at the end of the response text from both `"FullContent"` and `"DynamicContent"` via `StringDelete[..., stop ~~ EndOfString]`.

### Client-Side Emulation

When stop tokens are not supported, `emulatedStopTokens` (`SendChat.wl`) gives the stop tokens to detect client-side, or `None` if there are none:

- If the resolved value is `Missing[...]` (automatic stop tokens that aren't supported), the stop tokens that `chooseStopTokens` computes for the settings (e.g. `{ "\n/exec" }` for `"Simple"`, `{ "ENDTOOLCALL" }` for `"Textual"`/`"JSON"`, or `{ <EndToken> }` for `"Service"`).
- If the value is an explicitly given list and `stopTokensSupportedQ` is `False`, that list.

These are then detected client-side:

- **Streaming**: The `"BodyChunkReceived"` handler (`chatHandlers`) passes each chunk through `applyEmulatedStopTokens`, which accumulates the current round's text in `$emulatedStopBuffer` and checks it with `emulatedStopTokenTrim`. When a stop token is found, the text from the first stop token onward is discarded (including any part of it that was already written to the container when it arrived split across chunks), the streaming task is removed, and the response is processed as if the task had finished normally.
- **`"ForceSynchronous"`**: The complete response is checked with `emulatedStopTokenTrim` before response checking.

Matches within reasoning text are ignored by `dropReasoningPositions`, since server-side stop tokens wouldn't apply to it. This covers think tags (`<think ...>`, `<think>`, `<thinking>`), including reasoning summaries from the responses endpoint, which are streamed as `<think type='summary' id='...'>` text. A think tag that hasn't been closed yet (reasoning that's still streaming) extends to the end of the text.

Without emulation, a model that keeps writing after a tool call end token would bury its tool call in extra text (typically hallucinating the tool result), and a trailing end token would prevent the tool request parser from identifying the tool call.

### Integration Points

- **Dependencies**: Not in `$autoSettingKeyDependencies`, but implicitly depends on `"ToolMethod"`, `"ToolCallExamplePromptStyle"`, `"ToolsEnabled"`, and `"EndToken"` (resolved after `"ToolMethod"` in `resolveAutoSettings0`).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Not exposed in the preferences UI.

## `"TokenBudgetMultiplier"`

Multiplier applied to `MaxContextTokens` to produce the working token budget for chat message construction.

### Resolution

When `Automatic`, resolved by `resolveAutoSetting0` (`Settings.wl`) to `1` (no scaling).

### Accepted Values

Any non-negative numeric value (`$$size` pattern: non-negative `_Integer` or `_Real`, or `Infinity`), as well as `Automatic`.

- Values less than `1` (e.g., `0.8`) restrict the effective context to a fraction of the model's full window.
- Values greater than `1` allow exceeding the nominal context limit.

### Implementation

The token budget is computed by `makeTokenBudget` (`ChatMessages.wl`): `Ceiling[MaxContextTokens * TokenBudgetMultiplier]`. When set to an unspecified value (`Missing`, `Automatic`, or `Inherited`), the token budget equals `MaxContextTokens` unchanged.

Chat submissions use this budget for [context compaction](#context-compaction). Notebook reads still spend their own token budget one cell at a time, reducing the cell string budget as the remaining space decreases.

### Integration Points

- **Model-specific overrides**: None in `$modelAutoSettings`.
- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally by Chatbook for token budget management).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Not listed in `$popOutSettings`.

### Preferences UI

Not exposed in the preferences UI.
