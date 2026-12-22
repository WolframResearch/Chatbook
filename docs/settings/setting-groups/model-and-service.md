# Model and Service Settings

## `"Model"`

### Default Value

The default is defined via `RuleDelayed` (`:>`) in `$defaultChatSettings` (`Settings.wl`), so `$DefaultModel` is evaluated lazily each time the setting is accessed. Its value is `<|"Service" -> "LLMKit", "Name" -> Automatic|>`.

### Accepted Formats

The value can be specified in three ways:

1. **Association** with `"Service"` and `"Name"` keys (canonical form)
2. **Plain string** — interpreted as an OpenAI model name by `serviceName` (`Models.wl`) and converted to `{"OpenAI", model}` by `makeLLMConfiguration` (`SendChat.wl`)
3. **`{service, name}` list** — converted to an Association by `resolveFullModelSpec`

### Resolution Pipeline

Model is resolved **first** in the topological sort order (`$autoSettingKeyPriority` explicitly prepends `"Model"`). During `resolveAutoSettings` (`Settings.wl`), the model is resolved via `resolveFullModelSpec` (`Models.wl`):

1. Already-resolved models (with `"ResolvedModel" -> True`) are returned unchanged.
2. `{service, name}` lists and plain strings (as OpenAI models) are converted to Associations. An explicit `Automatic` (or `Inherited`) is resolved as `$DefaultModel`, the same as an unset `"Model"`.
3. **LLMKit service** with unspecified name: substitutes the actual backing service and model from `$defaultLLMKitService`/`$defaultLLMKitModelName` and sets `"Authentication" -> "LLMKit"`. The model name is the first entry of `$llmKitPreferredModels` (`Models.wl`, currently only `gpt-5.4`) that LLMKit lists as available for the user's subscription. Models that need the responses endpoint (`"ResponsesRequired"` in `$modelAutoSettings`: the `"GPT6Plus"` family, e.g. `gpt-6.2-sol`) are skipped when the installed paclets don't support it (`$responsesAPIAvailable`), and the last entry is used when none of them is listed and usable. None of them is in the list yet: one will be added before `gpt-5.4` once it has been tested end to end with LLMKit, since the default would switch as soon as the server lists it.
4. **Other services** with `"Name" -> Automatic`: calls `chooseDefaultModelName` (`Models.wl`), which tries in order:
   - The `$DefaultModel` name if the service matches
   - The service's registered `"DefaultModel"` property
   - The first model from the cached model list
   - `Automatic` as fallback
   - If no string name can be resolved, queries `getServiceModelList` and throws `$Canceled` if not connected

### Model Standardization

The resolved model is passed through `standardizeModelData` (`Models.wl`), which enriches the Association with computed metadata:

`"BaseID"`, `"BaseName"`, `"Family"` (from `modelNameData`), `"Date"`, `"DisplayName"`, `"FineTuned"`, `"Icon"`, `"Multimodal"`, `"Name"` (normalized via `toModelName`), `"Snapshot"`, and `"ResolvedModel" -> True`.

The `toModelName` function normalizes model name strings (e.g., CamelCase to lowercase with hyphens, `"ChatGPT"` to `"gpt-3.5-turbo"`).

### Dependent Settings

Many settings depend on the resolved Model via `$autoSettingKeyDependencies`:

`"Authentication"`, `"ForceSynchronous"`, `"HybridToolMethod"`, `"MaxCellStringLength"`, `"MaxContextTokens"`, `"MaxTokens"`, `"Multimodal"`, `"TokenizerName"`, `"ToolCallExamplePromptStyle"`, `"ToolCallRetryMessage"`, `"ToolExamplePrompt"`, `"ToolsEnabled"`

The `$modelAutoSettings` table (`Settings.wl`) does not contain overrides for the Model setting itself — the resolved model's service and name/family are used as lookup keys to resolve other settings. For a guide on adding entries to this table for new models, see [Adding Model Support](../../adding-model-support.md).

### Service Name Extraction

The service name is extracted from the model via `serviceName` (`Models.wl`), which checks for a `"Service"` key in the model Association. Plain strings default to `"OpenAI"`.

### Integration Points

- **LLM passthrough**: In `$llmConfigPassedKeys` (`SendChat.wl`), so it is passed through `LLMConfiguration` to the LLM service.
- **Notebook conversion**: Listed in `$popOutSettings` (`ConvertChatNotebook.wl`) as one of four settings shown during chat notebook conversion.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Programmatic access**: `SetModel` (`Models.wl`) accepts a string model name or Association and writes to the notebook's `TaggingRules`, optionally updating `` System`$LLMEvaluator `` via `LLMConfiguration`.

### Preferences UI

Exposed in `PreferencesContent.wl` in both the "Notebooks" tab and the "Services" tab via `makeModelSelector`, which provides a service selector popup menu and a model name selector popup menu (or text input). The UI reads and writes `CurrentChatSettings[$preferencesScope, "Model"]` as an Association. The `"ServiceDefaultModel"` setting remembers the last-selected model per service across service switches.

## `"Authentication"`

When `Automatic`, resolves based on the model specification: if the model has an explicit `"Authentication"` field, that value is used; if the model's `"Service"` is `"LLMKit"`, resolves to `"LLMKit"`; otherwise remains `Automatic` (uses the service's default authentication). Depends on `"Model"`. Passed directly to `LLMServices`Chat` and `LLMServices`ChatSubmit` (not via `LLMConfiguration`).

## `"RequestMethod"`

Selects the API endpoint used for chat requests.

### Values

- **`"ChatCompletions"`**: Requests use `LLMServices`ChatSubmit` (or `LLMServices`Chat` when `"ForceSynchronous"` is `True`).
- **`"Responses"`**: Requests use `LLMServices`ResponseSubmit` (or `LLMServices`Response`). This endpoint returns reasoning summaries along with an encrypted copy of the model's reasoning (a signature), which is sent back to the model in later requests. Requires `Wolfram/LLMFunctions` 2.4.0+ and `LLMConnections` 1.1.0+; if they are not installed, an explicit `"Responses"` setting fails with a `Chatbook::ResponsesAPIUnavailable` message.
- **`Automatic`**: Resolved by `chooseRequestMethod` (`Settings.wl`). Models with `"EnableResponses" -> True` in `$modelAutoSettings` (set for the `"GPT5"` family and inherited by later GPT models) resolve to `"Responses"` for the `"OpenAI"` service when the required paclets are available (`$responsesAPIAvailable`). With LLMKit (either as the model's service or through `"Authentication" -> "LLMKit"`), only models with `"ResponsesRequired" -> True` resolve to `"Responses"` (the `"GPT6Plus"` family, whose tools don't work with the chat completions endpoint), since the LLMKit server does not support the responses endpoint for the other models yet. `Wolfram/LLMFunctions` registers the endpoint for the `"LLMKit"` service only, so a model of another service with `"Authentication" -> "LLMKit"` can't be used this way. Everything else resolves to `"ChatCompletions"`.

Invalid values produce a `Chatbook::InvalidRequestMethod` message and fall back to `"ChatCompletions"`.

### Reasoning with the Responses Endpoint

- When `"Reasoning"` is a plain effort level (e.g. `"High"`), it is sent as `<| "effort" -> "high", "summary" -> "auto" |>` so that reasoning summaries are included (see `requestReasoningSummaries` in `SendChat.wl`). `"None"` and association values are sent as-is.
- Stop tokens are not supported by this endpoint, so `"StopTokens"` resolves to `Missing["NotSupported"]` (client-side stop token emulation is used where applicable).
- Streamed reasoning summaries are written to the response string as `<think type='summary' id='...'>...</think>`. The `id` refers to an entry in `$reasoningData` (`Reasoning.wl`), which stores the signature along with the service and model that produced it.
- A response can contain several reasoning items in a row (e.g. with high reasoning effort). These are combined into a single summary that stays open until some other output arrives, and its `"Signature"` and `"CallID"` are lists with a value for each item. When building messages, each item is recreated as a separate `<| "Type" -> "Reasoning", "Signature" -> ..., "CallID" -> ... |>` content part.
- Finished summaries are displayed with the `"ThoughtsOpener"` template box (or `"EmptyThoughts"`, which only shows the label, when there is no summary text), drawn like a collapsed tool call. Its arguments are the markdown-formatted text (as `TextData`, formatted without tool call or think tag rules), the label shown when it's open (e.g. "Thought for 3 seconds"), metadata such as `<| "Type" -> "Summary", "ID" -> ..., "Signature" -> ... |>` (or `<| "Type" -> "Literal" |>` for literal `<think>` text), and the preview shown when it's closed (the first line as plain text, see `thoughtsPreview` in `Formatting/Blocks.wl`). The metadata determines how the box is serialized, and allows the signature to be restored when constructing messages from a notebook in a new kernel session. While a summary is still streaming, it's a `"StreamingThoughts"` template box that only has the preview (with a progress indicator) and can't be opened. Chats saved by earlier versions can also have `"ThinkingOpener"` boxes (thoughts, label and metadata) for think tags that were never closed; they're drawn like `"ThoughtsOpener"` with the label in place of the preview. While streaming, the preview is the most recent bold heading (each reasoning item of a combined summary has one), see `streamingThoughtsPreview`.
- The time spent on each summary is stored as `"Duration"` (in seconds) with its data and shown in the opener label. The timer starts when the first chunk of a response is received (so it resets for each request, including requests that send tool results), restarts after any non-reasoning output, and stops when the summary ends. Literal `<think>` tags still use the older display-based timing.
- When constructing messages, summary text is never sent. With the Responses endpoint, each summary is replaced by its reasoning items (`<| "Type" -> "Reasoning", "Signature" -> ..., "CallID" -> ... |>` content parts), but only if the signatures were produced by the same service (signatures can't be decrypted by other services, e.g. OpenAI vs. LLMKit). Otherwise, summaries are removed.
- `SaveChat` stores the reasoning data referenced by a conversation as `"Reasoning"` attachments (alongside `"Expressions"` and `"ToolCalls"`), and `LoadChat` restores them.

### Dependencies

Depends on `"Authentication"` and `"Model"`. `"StopTokens"` and `"ToolResponseRole"` depend on this setting.

## `"EnableLLMServices"`

Controls whether Chatbook uses `LLMServices` for chat requests or falls back to direct API calls.

### Resolution

When `Automatic`, resolves to the internal `$useLLMServices` flag, which evaluates to `True` only if `$enableLLMServices` is `Automatic` or `True` AND the `Wolfram/LLMFunctions` paclet (version 1.2.2+) is installed (`Services.wl`).

### Behavior by Value

- **`True`**: Chat requests are routed through `LLMServices`Chat`/`LLMServices`ChatSubmit`, the OpenAI completion URL input is hidden from the preferences UI (`PreferencesContent.wl`), and available services are discovered dynamically.
- **`False`**: Chatbook falls back to direct API calls using legacy service configuration with `$fallBackServices`, and the OpenAI completion URL input is shown in the preferences UI.

### Implementation

The setting value is read from `CurrentChatSettings` and assigned to the `$enableLLMServices` variable in `Actions.wl` before each `sendChat` call. The `sendChat` function in `SendChat.wl` has a condition `/; $useLLMServices` that gates the primary chat execution path.

### Dependencies

Other settings depend on this:

- `HandlerFunctionsKeys` depends on `EnableLLMServices` for resolution order.
- `Multimodal` is declared as depending on both `EnableLLMServices` and `Model` (in `$autoSettingKeyDependencies`), but it resolves from the model alone (see `"Multimodal"` below).

### Inheritance and Overrides

This is a non-inherited persona value (listed in `$nonInheritedPersonaValues` in `Settings.wl`), meaning it retains its value from the notebook/cell scope rather than inheriting from the persona. No model-specific overrides exist.

### Preferences UI

Not exposed directly in the preferences UI.

## `"Multimodal"`

Controls whether Chatbook includes image data in messages sent to the LLM.

### Resolution

When `Automatic`, resolved by `multimodalQ` (`Settings.wl`), which returns whether the model supports multimodal input (via `multimodalModelQ` in `Models.wl`).

### Model Detection

The `multimodalModelQ` function (`Models.wl`) determines model capability by:

- Checking for an explicit `"Multimodal"` key in the resolved model Association (set during `standardizeModelData`, which adds `"Multimodal" -> multimodalModelQ @ model` to every resolved model)
- Matching known model name patterns (Claude 3+, GPT-4o/GPT-4o-mini/ChatGPT-4o, GPT-4-turbo with date suffix)
- Detecting "vision" in the normalized model name

Model-specific overrides in `$modelAutoSettings`:

- **`True`**: Claude 4, Claude 5, Gemini 2, Gemini 3, GPT-4.1, GPT-5, O1, O3, O4-Mini
- **`False`**: O1-Mini, O3-Mini

### Dependencies

Depends on `"EnableLLMServices"` and `"Model"` (declared in `$autoSettingKeyDependencies`).

### Implementation

The resolved value is stored in the `$multimodalMessages` global variable (`CommonSymbols.wl`) at three points in `SendChat.wl` (lines 90, 176, 298) and in `makeChatMessages` (`ChatMessages.wl`), and is preserved across handler evaluation via `ChatState.wl`.

When `True`, `makeMessageContent` (`ChatMessages.wl`) processes cell content through `expandMultimodalString`, which:

1. Splits strings on expression URI patterns
2. Calls `inferMultimodalTypes` to classify content as `"Text"` or `"Image"`
3. Produces multimodal message content (with image data)

**Image constraints:**

- `allowedMultimodalRoles` (`ChatMessages.wl`) restricts multimodal content to `"User"` role messages for the responses endpoint with any model (it rejects images in assistant and system messages) and for GPT-4o models, and allows `All` roles otherwise. With the responses endpoint, images in a tool's output are sent in a user message: for `"ToolMethod" -> "Service"`, one that follows the tool's output (`toolResponseImagesMessage` in `SendChat.wl`), since the endpoint only gets that output as text.
- Images are resized via `resizeMultimodalImage` (`ChatMessages.wl`) to fit within `$maxMMImageSize` dimensions before encoding.

**Serialization:** In `Serialization.wl`, the related `$multimodalImages` variable (derived from `$contentTypes`) controls whether graphics boxes are encoded as image URIs (`toMarkdownImageBox`) or replaced with `"[GRAPHIC]"` placeholders, and whether `"Picture"` style cells are serialized as image URIs. Graphics exceeding `$maxBoxSizeForImages` bytes fall back to non-multimodal serialization. Chats get plain image links (`![Image](attachment://content-id)`): the chat-only callers of `CellToString` (`cellToString` in `ChatMessages.wl`, the Wolfram|Alpha tool and the notebook tools) set `$uriBoxWrappers` to `False`. Elsewhere, in public `CellToString` output and the stored RAG data of `ProcessNotebookForRAG`, the link is in a `MarkdownImageBox` wrapper (`AudioBox` and `VideoBox` for audio and video). Stored documentation keeps its wrappers too.

### Chat Mode Overrides

- **ContentSuggestions** mode sets its own `$wlSuggestionsMultimodal`, `$textSuggestionsMultimodal`, and `$notebookSuggestionsMultimodal` flags (all `False`).
- **ChatTitle** (`ChatTitle.wl`) uses `$multimodalTitleContext = False` for title generation.

### Integration Points

- **LLM passthrough**: Not in `$llmConfigPassedKeys` (not passed to the LLM service; used internally by Chatbook for message content processing).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Exposed in `PreferencesContent.wl` under the "Features" section as a PopupMenu with three options: `Automatic` ("Enabled by Model"), `True` ("Enabled Always"), and `False` ("Enabled Never"), reading and writing `CurrentChatSettings[$preferencesScope, "Multimodal"]`.
