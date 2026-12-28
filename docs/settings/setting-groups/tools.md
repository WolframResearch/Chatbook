# Tools Settings

## `"Tools"`

Tool definitions available to the LLM, resolved as a list of `LLMTool` objects during chat processing.

### Accepted Values

- **`Automatic`** (default) — resolve from persona and defaults
- **`None`** — no tools
- **`All`** — all available tools
- **`Inherited`** — inherit from parent scope
- **List of strings** — e.g., `{"WolframLanguageEvaluator", "WebSearcher"}`
- **List of `LLMTool` objects**
- **Mixed list** — strings, `LLMTool` objects, rules (`name -> tool`), and `ParentList`

After resolution, the value is always a flat list of `LLMTool` objects (`{ ___LLMTool }`).

### Resolution

Resolution only occurs when `ToolsEnabled` is `True`; otherwise the setting remains unchanged. The process works as follows:

1. `initTools` initializes the tool system.
2. `selectTools` determines which tools are active based on three inputs:
   - Tool names from `getToolNames`
   - Per-persona tool selections from `getToolSelections` (stored in `"ToolSelections"`)
   - Per-tool selection types from `getToolSelectionTypes` (stored in `"ToolSelectionType"`)
3. The resolved `$selectedTools` association (filtered by `toolEnabledQ`, which checks each tool's `"Enabled"` key) is stored as `Values @ $selectedTools` (a list of `LLMTool` objects) back into the `"Tools"` key of the settings.
4. If any of the [notebook tools](#notebook-tools) is selected, `"MaxToolResponses"` is raised to at least 20 (`notebookToolResponses`).

A built-in tool can be version-gated through its `"Enabled"` and `"Hidden"` keys: `FileReader` wraps `FormatUtilities`LLM`ReadFile` and requires Wolfram 15.1, so on earlier versions it stays in `$DefaultTools` (persona tool lists that name it remain valid) but is filtered out by `toolEnabledQ` and hidden from the tool manager UI.

`"Enabled"` can also limit a tool to certain chat modes. `NotebookReader` (`Tools/DefaultToolDefinitions/NotebookReader.wl`, short name `nb_read`) lets the model read the user's notebook on demand, so it is only enabled in sidebar and Notebook Assistant window chats (`$SidebarChat` or `$WorkspaceChat`, which `resolveAutoSettings0` sets before `resolveTools`). It is hidden from the tool manager UI and is not in any persona's tool list. Instead, the notebook assistance settings (`$notebookAssistanceBaseSettings` in `ChatModes/ShowNotebookAssistance.wl`) add it to `"Tools"`, which personas splice in through `ParentList`. The tool:

- Reads the same notebook as the automatic notebook context: the focused notebook in the Notebook Assistant window, or the notebook that contains the sidebar.
- With the default `"scope" -> "selection"`, gives the same view as the automatic notebook context (`getContextFromSelection` in `ChatModes/Context.wl`): the cells around the user's selection, marked with `<selection>`. Relative times like "(3 minutes ago)" are left out of the metadata, because tool results stay in the conversation.
- With `"scope" -> "all"`, gives the notebook from the beginning, up to 50 cells at a time. A page that does not fit in the token budget ends early, so it never skips cells. The optional `"offset"` parameter is the 1-based index of the first cell, and each result says which cells it shows and the offset of the next page.
- Is not selected when `"AllowSelectionContext"` is not `True` (the user turned notebook content off, e.g. with the sidebar's "Ignore notebook content"). `selectTools` in `Tools/Common.wl` drops it in that case. If it is called anyway, it gives an explanation instead of notebook content, as it does when there is no notebook.
- Is not selected in a chat that has the [notebook tools](#notebook-tools) either: `selectTools` drops it when ReadCells is selected, since ReadCells with `cells` `selection` gives what its default scope gives. So a chat has one tool that shows the user's selection, and the tool is NotebookReader where the notebook tools are not supported (Wolfram 15.0, the cloud, a front end without snapshots).
- Leaves out the "user does not see the output of this tool call" notice that other tool results with images get (`checkMarkdownOutput` in `SendChat.wl`), since the content comes from the user's own notebook.
- Does not change the chat's own notebook context state (`$contextPrompt`, `$selectionPrompt`, `$contextImages`, and so on).
- In a chat that has some of the [notebook tools](#notebook-tools) but not ReadCells (its own `"Tools"` setting names them), gives the cells in the cell syntax with the cell ids of those tools, as the automatic notebook context does (see [The Context and the Prompt](../../notebook-tools.md#the-context-and-the-prompt)).

#### Notebook Tools

The notebook tools (ListNotebooks, OpenNotebook, GetOutline, ReadCells, SearchNotebook, EditInCell, WriteCells, CloseNotebook; `Tools/NotebookTools.wl`, registered in `Tools/DefaultToolDefinitions/NotebookTools.wl`) let the model read the user's notebooks and edit them through hidden snapshots, whose edits the user is shown as a comparison in the notebook right after each call (those of a file or a new notebook when the chat's turn ends). See [Notebook Tools](../../notebook-tools.md). Like NotebookReader, they are listed in `$notebookAssistanceBaseSettings["Tools"]` and in no persona's tool list, and:

- Are enabled only in sidebar and Notebook Assistant window chats, and only where `notebookToolsSupportedQ[]` is `True`: not in the cloud, with a front end. If the front end makes no snapshots (15.0 and the stock 16.0.0), the edits of a turn wait until the user applies them ([Notebook Edits Without Snapshots](../../staged-notebook-edits.md)).
- Are hidden from the tool manager UI, since they are enabled only in those chats.
- Are dropped when [`"NotebookEditing"`](#notebookediting) is off.
- Are dropped with NotebookReader when `"AllowSelectionContext"` is not `True`, since they read the user's notebooks. So the sidebar only offers them when "Ignore notebook content" is unchecked.
- Take NotebookReader's place: a chat in which ReadCells is selected does not get NotebookReader, though the settings name both. ReadCells with `cells` `selection` gives the cells around the user's selection (the notebook context as it is now), its result leaves out the "user does not see the output" notice like NotebookReader's, and its label is NotebookReader's ("Reading <title>").
- Raise `"MaxToolResponses"` to at least 20 when any of them is selected, since one edit takes several calls (read, edit, fix). A larger value is kept.
- Put the notebook context of the chat into the cell syntax when any of them is selected (`notebookToolsSelectedQ`), and with it what ReadCells gives for `selection` and the results of NotebookReader in a chat that still has it, and add the `"CellSyntax"` base prompt component, which tells the model how to read it (`needsSettingsBasePrompts` in `ChatMessages.wl`).

The `getToolNames` function (`Tools/Common.wl`) determines the initial tool name list through a two-level dispatch:

- If the persona declares tools (via `LLMEvaluator["Tools"]`), persona tools and setting-level tools are combined.
- If the persona sets `None`, no tools are used.
- If the persona uses `Automatic`, `Inherited`, or `ParentList`, default tools are used.
- `ParentList` within a persona's tool list causes the parent scope's tools to be spliced in at that position.

### LLM Configuration

Consumed in two places:

1. **`makeLLMConfiguration`** (`SendChat.wl`) — when `ToolMethod` is `"Service"` or `HybridToolMethod` is `True`, tools are passed to `LLMConfiguration` as `"Tools" -> toCustomTools[as, Cases[Flatten @ {as["Tools"]}, _LLMTool]]` (see [Custom Tools](#custom-tools)), enabling the LLM service's native tool calling API. When neither condition holds, tools are omitted from `LLMConfiguration` and tool calling is handled entirely through prompt-based instructions.
2. **`constructLLMConfiguration`** (`LLMUtilities.wl`) — tools are read from `settings["Tools"]`, each processed by `addToolPostProcessing`, validated with `ConfirmMatch[..., { ___LLMTool }]`, and passed to the `LLMConfiguration`.

If `WolframLanguageEvaluator` is among the selected tools, `resolveTools` triggers the `"WolframLanguageEvaluatorTool"` base prompt component via `needsBasePrompt`.

### Persona Overrides

- **AgentOne / AgentOneCoder**: `{"WolframLanguageEvaluator", "DocumentationSearcher", "DocumentationLookup", "WolframAlpha", ParentList}`
- **CodeAssistant**: `{"WolframLanguageEvaluator", "DocumentationSearcher", "DocumentationLookup", "WolframAlpha", "WebFetcher", "FileReader", ParentList}`
- **NotebookAssistant / WolframAIAssistant**: `{"WolframLanguageEvaluator", "DocumentationSearcher", "DocumentationLookup", "WolframAlpha", "CreateNotebook", "WebFetcher", "FileReader", ParentList}`
- **Wolfie**: `{"WolframLanguageEvaluator", "DocumentationSearcher", "DocumentationLookup", "WolframAlpha", "WebSearcher", "WebFetcher", "FileReader", ParentList}`
- **Birdnardo**: `{"WolframLanguageEvaluator", "DocumentationSearcher", "DocumentationLookup", "WolframAlpha", "WebSearcher", "WebFetcher", "WebImageSearcher", "FileReader", ParentList}`
- **WolframAlpha**: `{"WolframAlpha", ParentList}`
- **PlainChat**: `{"WebSearcher", "WebImageSearcher", "WebFetcher", "FileReader", ParentList}`
- **CodeWriter**: `{ParentList}`
- **RawModel**: `None` (no tools)
- **Wolfie / Birdnardo / NotebookAssistant**: custom tool lists with `ParentList`

The personas with tools list `"DocumentationLookup"` because their `"RelatedDocumentationList"` prompt generator gives a catalog of documentation snippets, which the model retrieves with that tool (see [`"PromptGenerators"`](prompting.md#promptgenerators)).

### Integration Points

- **Dependencies**: Depends on `"LLMEvaluator"` and `"ToolsEnabled"` (declared in `$autoSettingKeyDependencies`).
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (not passed directly; conditionally included by `makeLLMConfiguration` as described above).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations. Not listed in `$modelInheritedLists`.
- **ChatPreferences tool**: Listed in `$usableChatSettingsKeys` with an `interpretTools` validator that checks tool names against `$AvailableTools`.
- **Dynamic tracking**: Changes trigger `$toolsTrigger` (`Dynamics.wl`), updating tool-dependent UI elements.

### Preferences UI

Exposed indirectly via the "Tools" tab (`PreferencesContent.wl`), which renders the `toolSettingsPanel` (`ToolManager.wl`) providing a grid interface to install, enable/disable, and configure tools per persona.

## `"Skills"`

[Agent skills](https://agentskills.io) available to the LLM, resolved as a list of `LLMSkill` objects during chat processing. A skill is a directory containing a `SKILL.md` file (YAML frontmatter with a `name` and `description`, followed by markdown instructions) and optional supporting files such as `references/`, `scripts/`, or `assets/`.

### Accepted Values

- **`Automatic`** (default) — the built-in skills that are enabled by default (currently none; see [Built-in Skills](#built-in-skills))
- **`None`** — no skills, also none of the skills that the persona requests
- **`All`** — all built-in skills, including opt-in skills
- **`Inherited`** — inherit from parent scope
- **A skill name** — e.g., `"resource-function-authoring"`, or a list of names
- **List of `LLMSkill` objects**
- **Mixed list** — names, `LLMSkill` objects, and `ParentList` (which includes the default skills)

After resolution, the value is always a flat list of `LLMSkill` objects (`{ ___LLMSkill }`). In saved chats and the data kept for each chat output, `toSmallSettings` (`SendChat.wl`) replaces them with their names, since they contain the full text of the skills.

### Resolution

`resolveSkills` (`Skills.wl`) runs in `resolveAutoSettings0` just before `resolveTools`:

1. If `"ToolsEnabled"` is not `True`, the setting resolves to `{}`, since skills can only be activated with a tool call.
2. Names are looked up in `$DefaultSkills`. Unknown names issue a `Chatbook::SkillNotFound` message and are skipped; other invalid values issue `Chatbook::InvalidSkillSpecification`.
3. `LLMSkill` objects are used as given. When several skills have the same name, the last one wins.

Before that, `requestedSkills` leaves out the names in `$notebookEditingSkills` in the cloud, and where notebook editing is a preview that the user hasn't turned on (see [`"NotebookEditing"`](#notebookediting)), without a message and without importing the skills.

Chatbook only reads the association inside `LLMSkill[<|...|>]` (`"Name"`, `"Description"`, `"Location"`, and `"Body"`), so it doesn't depend on the `LLMSkill` implementation in LLMFunctions.

### Skill Tool

When at least one skill is resolved, `selectTools` (`Tools/Common.wl`) calls `selectSkillTool`, which adds an `ActivateSkill` tool (machine name `activate_skill`, short name `skill`) to the selected tools. It is removed again when no skills are resolved. The tool is built by `makeSkillTool` for the resolved skills and is not part of `$DefaultTools`, so it doesn't appear in the tool manager. It still counts as a simple tool (`skillToolQ` in `simpleToolQ`), so adding skills doesn't stop `"ToolMethod"` from resolving to `"Simple"`.

The tool takes two parameters:

- **`name`** (required) — an enum of the resolved skill names.
- **`path`** (optional) — a file to read, relative to the skill directory. It defaults to `SKILL.md`.

Reading `SKILL.md` gives the skill body without its frontmatter, wrapped in `<skill_content name="...">`, followed by the skill directory and a `<skill_resources>` listing of the other files in the skill. The listing skips hidden files, `__pycache__`, and `node_modules`, and shows up to 50 files. Other files are returned in a `<skill_file name="..." path="...">` wrapper and truncated after 2^16 characters. Only UTF-8 text files up to 4 MB can be read. Paths that leave the skill directory or refer to hidden files, `__pycache__`, or `node_modules` are rejected. Errors are returned to the LLM as `"Error: ..."` strings, while the tool call box shows the corresponding `Failure`.

Symbolic links are resolved with `AbsoluteFileName` before reading, since a skill downloaded from elsewhere (e.g. a cloned repository) can contain links to any file on the machine. A file can only be read if its resolved location is inside the resolved skill directory and is not a hidden or ignored file, and the same applies to `SKILL.md` when a skill is loaded. The listing skips links that don't meet this condition and doesn't follow linked directories. The skill directory itself can be a link.

Skills whose `"Location"` is not a directory containing a `SKILL.md` file (e.g., `LLMSkill` objects created in memory) only provide their instructions.

### System Prompt

`getSkillsPrompt` adds a `# Skills` section after the tool instructions in the system prompt (the `Skills` slot of `$promptTemplate` in `ChatMessages.wl`). It lists the `name` and `description` of each resolved skill in an `<available_skills>` block and tells the LLM to call the skill tool when a task matches a skill's description. Names and descriptions are not XML-escaped: with entities such as `&quot;` in the prompt, models also write entities instead of the raw characters in their notebook edits. The section is omitted when there are no resolved skills.

### Built-in Skills

Built-in skills live in `AgentTools/AgentSkills/<name>/SKILL.md` in the paclet. They are loaded by `getBuiltInSkills` and available as `$DefaultSkills`, an association of skill names to `LLMSkill` objects. Parsed skills are cached until their `SKILL.md` file is modified.

`getSkills` only imports the built-in skills that the setting can use (`builtInSkillPattern`): `Automatic` skips the directories of `$optInSkills`, names only import the matching directories, `All` imports everything, and `None` doesn't look for built-in skills at all. Built-in skills are selected by directory name before they are imported, so a built-in skill's `name` must match its directory name (checked by the `BuiltInSkills-NamesMatchDirectories` test).

The frontmatter is read by `simpleYAML`, a small parser for the usual form: `key: value` lines with plain, single-quoted or double-quoted (without escapes) string values, and keys such as `metadata:` followed by an indented map of the same. Anything else (block scalars, lists, escapes, values that YAML would read as numbers, booleans or null, ...) goes to `ImportString[yaml, "YAML"]`. The first YAML import in a session loads the importer, which takes about 0.6 s, so keep the frontmatter of built-in skills in the simple form (checked by the `SimpleYAML-BuiltInSkills` test).

The parser is lenient: it strips a byte order mark, normalizes line endings, and retries YAML with unquoted colons in values (e.g. `description: Use when: ...`) as block scalars. The name falls back to the directory name. A skill without a description is skipped.

Skills listed in `$optInSkills` are excluded from `Automatic` and `ParentList`, so they are only used when requested by name or with `All`:

- **`resource-function-authoring`** — creating, filling in, checking, test-deploying and updating [Wolfram Function Repository](https://resources.wolframcloud.com/FunctionRepository) definition notebooks, and answering reviewers' comments. Built-in personas that have the `WolframLanguageEvaluator` tool request it by name, except AgentOne and AgentOneCoder (see [Persona Overrides](#persona-overrides-1)), and it is [activated automatically](#notebook-skills) for function definition notebooks. It edits the user's notebook, so it is in `$notebookEditingSkills`: in 15.0 and the stock 16.0.0, a chat only has it if the user turned on [`"NotebookEditing"`](#notebookediting), also if the chat's settings name it. In the cloud, which has no notebook editing, its name has no effect. `All` and an `LLMSkill` object still give it. Kernels without a front end aren't affected.

Built-in skills are also offered to other AI apps through the `"AgentTools"` paclet extension in `PacletInfo.wl` (`"AgentSkills" -> {...}`), which is why they live in `AgentTools/AgentSkills`: `AgentTools` is the extension's default root. Validate the extension with ``Wolfram`AgentTools`ValidateAgentToolsPacletExtension[PacletObject["Wolfram/Chatbook"]]``. Validating and installing the skills needs AgentTools 2.2.37 or later: earlier versions, such as the 2.2.29 in Wolfram 16.0, list the extension but fail to read its skills. Skills exported this way can't rely on the Notebook Assistant's tools, so they need a section for apps that only have a Wolfram Language evaluator.

### Notebook Skills

Some skills belong to a kind of notebook. When the notebook that a Notebook Assistant window or sidebar chat is about (its notebook context, see [`"AllowSelectionContext"`](personas-and-ui.md#allowselectioncontext)) is a resource definition notebook whose `"ResourceType"` tagging rule is in `$notebookTypeSkills` (`Skills.wl`), and the chat's resolved skills include that type's skill, `notebookSkillMessages` adds the skill's instructions as a system message, as if the model had called the skill tool, so that the model doesn't have to recognize the notebook itself:

| `"ResourceType"` | Skill |
| --- | --- |
| `"Function"` | `resource-function-authoring` |

A resource definition notebook also has the tagging rule `"ResourceCreateNotebook" -> True` (`definitionNotebookType` in `FrontEnd.wl`). The preview of a definition notebook and the documentation notebook of a deployed resource have a `"ResourceType"` without it, so they don't count.

The message is a prompt cache turn message (`notebookContextTurnMessages` in `ChatModes/Context.wl`, see [`"PromptCacheOptimization"`](prompting.md#promptcacheoptimization)), so it is kept in later requests of the same turn and replayed in later turns. It is added once per conversation: `skillActivatedQ` looks for the skill's `<skill_content name="...">` marker in the turn messages and in earlier responses, which have the tool's result if the model activated the skill itself. With `"PromptCacheOptimization"` off (as it is for some services and models), the message isn't added, but the notebook metadata line still names the resource type (`"ResourceType"` in `notebookInformation`), so the model can activate the skill itself. Without notebook context, the model only has the skill catalog.

To add a notebook skill, add the notebook's `"ResourceType"` with the skill name and a short description of the notebook to `$notebookTypeSkills`. Costs: reading the tagging rules is one front end call, and a second one for notebooks that have a `"ResourceType"`. A call takes about 0.15 ms when the front end is idle, but in a chat it can wait for the front end, from 0.2 ms to tens of ms. `notebookInformation` and `notebooksInformation` make these calls, and so does `notebookSkillMessages` in the first turn of a sidebar chat, where the notebook information isn't known (the sidebar's notebook doesn't change, so later turns don't read it). Building the message takes about 4 to 6 ms, once per conversation.

### Persona Overrides

- **RawModel**: `None` (no skills)
- **Birdnardo**, **CodeAssistant**, **NotebookAssistant**, **Wolfie** and **WolframAIAssistant**: `{"resource-function-authoring", ParentList}`. Every built-in persona with the `WolframLanguageEvaluator` tool requests this skill, except AgentOne and AgentOneCoder, which run through an API without a notebook. The `PersonaSkills-EvaluatorPersonas` test checks this

### Integration Points

- **Dependencies**: Resolved after `"ToolsEnabled"` in `resolveAutoSettings0`.
- **LLM passthrough**: Not passed to `LLMConfiguration` as `"Skills"`. The skill tool is included in `"Tools"` and the catalog in the system prompt, so `GenerateLLMConfiguration` includes both. It doesn't read the user's settings, so where notebook editing is a preview, it needs `"NotebookEditing" -> True` in its options to include the `resource-function-authoring` skill.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations. A persona's list is merged with the chat's value like other persona settings: `ParentList` in the persona's list stands for the chat's value when that is set, and for the default skills otherwise. A chat value of `None` gives no skills, also with a persona's list (`toSkillRules`), so it turns off the skills that a persona requests. `makeCurrentRole` drops the persona's unresolved `"Skills"` value along with `"Tools"` when building the system prompt.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolsEnabled"`

Whether tools are enabled for the current chat.

### Accepted Values

`Automatic`, `True`, or `False`.

### Resolution

When `Automatic`, resolved per model via `toolsEnabledQ` (`Settings.wl`):

1. If explicitly set to `True` or `False`, that value is used directly.
2. If `ToolCallFrequency` is non-positive (`0` or negative), returns `False`.
3. If the model has a model-specific override in `$modelAutoSettings`, that value is used.
4. The model name is checked against `$$disabledToolsModel` — models matching `"chat-bison-001"`, `"gemini-1.0-pro"` (and variants), `"gemini-pro-vision"`, or `"gemini-pro"` (case-insensitive) return `False`.
5. All other models return `True`.

### Model-Specific Overrides

- **`False`**: GoogleGemini GeminiPro, GoogleGemini GeminiProVision, O1Mini
- **`True`**: GoogleGemini Gemini2, GoogleGemini Gemini3

### Downstream Effects

- **Tool resolution**: `resolveTools` (`Tools/Common.wl`) only initializes and selects tools when `ToolsEnabled` is `True`; otherwise the `"Tools"` setting remains unchanged.
- **Tool prompt**: `getToolPrompt` (`ChatMessages.wl`) returns `""` when `False`, suppressing tool instructions in the system prompt.
- **Discourage extra tool calls**: `discourageExtraToolCallsQ` returns `False` when `ToolsEnabled` is `False`.
- **Response handling**: `checkResponse` (`SendChat.wl`) has a special pattern for `ToolsEnabled -> False` that either writes the result directly or defers it based on `$AutomaticAssistance`.
- **Stop tokens**: `chooseStopTokens` (used by `autoStopTokens`) returns `{ "[INFO]" }` when `$AutomaticAssistance` is `True` and `ToolsEnabled` is `False`, otherwise `None`.
- **Hybrid tool method**: `hybridToolMethodQ` returns `False` when `ToolsEnabled` is `False`.
- **Tool example prompt style**: `chooseToolExamplePromptStyle` returns `None` when `ToolsEnabled` is `False`.
- **Tool Manager warning**: `toolModelWarning` (`ToolManager.wl`) displays the localized `"ToolManagerToolsDisabled"` warning when `False`.

### Integration Points

- **Dependencies**: Depends on `"Model"` and `"ToolCallFrequency"` (declared in `$autoSettingKeyDependencies`). Is a dependency for `"HybridToolMethod"`, `"ToolCallExamplePromptStyle"`, and `"Tools"`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally by Chatbook to gate tool-related features).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- Not listed in `$usableChatSettingsKeys`, `$popOutSettings`, or `$modelInheritedLists`.

### Preferences UI

Exposed via `makeToolsEnabledMenu` (`PreferencesContent.wl`) as a `PopupMenu` with three choices: "Enabled by Model" (`Automatic`), "Enabled Always" (`True`), and "Enabled Never" (`False`), in the Features content section.

## `"NotebookEditing"`

Whether the sidebar and the Notebook Assistant window get the [notebook tools](#notebook-tools), where they are supported.

### Accepted Values

`Automatic` (default), `True`, or `False`.

### Resolution

`notebookEditingQ` (`Tools/NotebookTools.wl`) resolves it when a chat that can have the tools selects them (`selectTools` in `Tools/Common.wl`, after the `"Enabled"` checks). `Automatic` is `True`, except where notebook editing is a preview: in a front end without snapshots (15.0 and the stock 16.0.0, see [Notebook Edits Without Snapshots](../../staged-notebook-edits.md)), where it is `False`. When it is off, the chat has NotebookReader instead of the tools.

### Integration Points

- **Skills**: where notebook editing is a preview, `requestedSkills` (`Skills.wl`) leaves out the skills that need it (`resource-function-authoring`) while it is off, in every chat, also in chat notebooks (which never have the notebook tools). In the cloud, it leaves them out whatever the setting is.
- **Assistant warm-up**: `initializeCellSyntax` (`ChatModes/UI.wl`) only loads CodeParser for the cell syntax when it is on in the `$FrontEnd` settings.
- Not listed in `$usableChatSettingsKeys`, `$popOutSettings`, or `$nonInheritedPersonaValues`.

### Preferences UI

Exposed via `makeNotebookEditingCheckbox` (`PreferencesContent.wl`) as the checkbox "Allow the AI Assistant to edit notebooks" in the Features section of the Notebooks tab, labeled "Preview" where notebook editing is a preview. Not shown in the cloud. The tab's reset button resets it.

## `"AutoApplyNotebookEdits"`

Whether the edits that the [notebook tools](#notebook-tools) make to a notebook are applied without asking the user.

### Accepted Values

`Automatic` (default) or `True`. Any value other than `True` asks.

### Resolution

`autoApplyEditsQ` (`Tools/NotebookTools.wl`) reads it with `CurrentChatSettings[nb, "AutoApplyNotebookEdits"]` for the edited notebook, not for the chat, so a notebook inherits it from `$FrontEndSession` and `$FrontEnd`. It reads it without the chat's cache of settings, so a change that the user makes during a turn counts for that turn. With `True`, the end of the chat's turn presses the button that applies the edits: Apply in the bar of [Notebook Edits Without Snapshots](../../staged-notebook-edits.md), or Accept All in CellDiff's toolbar ([Showing the Edits](../../notebook-tools.md#showing-the-edits)). The button's evaluation runs after the turn, and its writes are one Undo step, as when the user clicks it. If the user stopped the chat with its stop button, the edits wait for the user instead. An abort or a failed request doesn't count as that. Without snapshots, the result of a writing tool tells the model that its edits are applied after the turn, rather than that they wait.

### Preferences UI

- **The bar and the toolbar** have a menu (`approvalMenu`): "Always ask", "Don't ask again" (`$FrontEnd`), "Don't ask again this session" (`$FrontEndSession`) and "Don't ask again for this notebook" (the notebook's own `TaggingRules`, saved with it). It starts at the narrowest of these scopes that has `True` (`approvalChoice`). A choice resets the setting for the notebook, the session and `$FrontEnd`, and sets `True` for its own scope right away (`setEditApproval`, the `ChatbookAction` `"AutoApplyNotebookEdits"`), so the setting is what the menu says. Apply, Discard, Accept All and Reject All still decide the edits that are shown. Only the toolbar that is attached at the end of the turn has the menu: the copy that the notebook's dynamic expression attaches when the notebook is opened again is CellDiff's own, which needs no Chatbook. Like the Tool Manager's scope menu (`scopeSelector`), the menu is an `ActionMenu` whose label shows the choice and an arrow in the look of the buttons beside it: Review and Discard in the bar (`editsButtonFace`), and a framed button of CellDiff's in the toolbar (`toolbarMenuLabel`, with CellDiff's `CellDiffToolbarButton` and `CellDiffToolbarGroup`).
- **The preferences**: `makeAutoApplyNotebookEditsCheckbox` (`PreferencesContent.wl`) shows "Ask before applying the AI Assistant's notebook edits" under the notebook editing checkbox, checked unless the setting is `True` for `$FrontEndSession` (which inherits `$FrontEnd`). Checking it resets both, and unchecking it sets `True` for `$FrontEnd`. Not shown in the cloud. The tab's reset button resets both too.
- **One notebook**: the Advanced Settings of its Notebook Properties (`createMenuAdvancedSettings` in `UI.wl`) have the checkbox "Apply without asking" under "AI Assistant Edits", for the notebook's own value. Unchecked, the notebook inherits the setting. Not shown for a cell or in the cloud. Once a notebook's edits are approved, a bar or toolbar only waits in it after Stop, so this checkbox (or the preferences, for the session and `$FrontEnd`) is how the user asks again.

### Known Gaps

- A notebook's own `True` is saved with it, so whoever opens a copy of the file has its edits applied without asking too.
- After Stop, the edits only wait until the chat's next turn that edits the notebook, whose end applies them with its own. Without snapshots, a turn that only reads the notebook applies them too.
- The notebook's checkbox only shows its own value: it is unchecked while `$FrontEnd` or the session approves edits.
- A file that wasn't open when the snapshot was made is shown as a comparison with CellDiff's own toolbar, without the menu, and is not accepted automatically.
- With snapshots, the model is not told that its edits are accepted when the turn ends: the descriptions of EditInCell and WriteCells and the `"CellSyntax"` prompt say that the user accepts or rejects them. The user still sees the changes during the turn, and can reject one with the controls of its cell.
- Undo of an automatic Accept All gives back the changes as CellDiff shows them, without the toolbar, as Undo of a click on Accept All does.

## `"ToolMethod"`

Controls the mechanism by which the LLM invokes tools.

### Accepted Values

- **`"Service"`** — uses the LLM service's native tool calling API
- **`"Simple"`** — uses slash-command format with `/exec` markers
- **`"Textual"` / `"JSON"`** — uses `ENDTOOLCALL`-based prompt format
- **`Automatic`** — resolved dynamically

### Resolution

When `Automatic`, resolved by `chooseToolMethod` (`Settings.wl`): if all resolved tools are "simple tools" (members of `$DefaultTools`, or the `ActivateSkill` tool added for [skills](#skills)), resolves to `"Simple"`; otherwise remains `Automatic` (treated as a generic prompt-based method using `ENDTOOLCALL` markers). Automatic resolution happens in `resolveAutoSettings0` after `Tools` has been resolved.

### Effects by Method

**LLM Configuration:**
- `"Service"`: `makeLLMConfiguration` passes `"ToolMethod" -> "Service"` and `LLMTool` definitions to `LLMConfiguration`.
- Non-`"Service"`: Tool definitions are omitted from `LLMConfiguration`; tool calling is handled through prompt-based instructions.

**Tool Prompts** (`makeToolPrompt` in `Tools/Common.wl`):
- `"Service"`: The pre, listing and post prompts are `Nothing` (the service gets the tool definitions). The example conversations (`"ToolExamplePrompt"`) are still included.
- `"Simple"`: Uses `$simpleToolPre`/`$simpleToolListing`/`$simpleToolPost`.
- Other methods: Uses `$toolPre`/`$toolListing`/`$toolPost`, and `$toolPostRetry` (the `/retry` instructions) unless `"PromptCacheOptimization"` is `True`.

**Message Preparation:**
- `"Service"`: `prepareMessagesForLLM0` rewrites messages via `rewriteServiceToolCalls`, which turns the tool calls of earlier messages into tool request and tool response objects (`toolStringSplit`). A call whose tool isn't available for the request, or whose arguments aren't valid JSON, stays text, as the other methods send it (GH#2075), unless an earlier request in the session already rebuilt it while its tool was available.
- Other methods: `"ToolRequests"` and `"ToolResponses"` keys are dropped from messages, and the whitespace around tool calls in assistant messages is normalized (`normalizeToolCallWhitespace`), so that the text sent during a turn stays a prefix of the history rebuilt from the output cell (GH#1976).

**Parallel tool calls**

With ``"RequestMethod" -> "Responses"``, the model can request several tools in one response. Chatbook streams the first call and queues the rest until the response finishes. It evaluates them in order because tools can share kernel and notebook state. Each call counts toward [the tool limit](#maxtoolresponses). If the batch exceeds the remaining allowance, Chatbook sends the results it has with the usual final-call hint.

With ``"ToolMethod" -> "Service"``, one follow-up request contains all the calls, then all the outputs with matching IDs. The notebook displays each result beside its call. Chatbook remembers the batch IDs for up to 1,000 calls so later requests can reconstruct the same order from the notebook. After a kernel restart or cache eviction, older calls replay as individual call and result pairs.

**Tool Call Parsing:**
- `"Simple"`: Uses `simpleToolRequestParser`.
- Other methods: Uses `toolRequestParser`.

**Structured parameters with `"Simple"`:** Simple tool calls give every parameter as text. A parameter whose interpreter takes a list or an object (`RepeatingElement`, `CompoundElement` or `AnySubset`, such as EditInCell's `edits` among the [notebook tools](#notebook-tools)) is listed with the type `JSON`, and `simpleToolRequestParser` reads its value as JSON (`readJSONParameters` in `Tools/Common.wl`) before the tool's interpreter gets it. A value that isn't a JSON array or object stays a string, so the interpreter reports it.

**Native calls with the hybrid tool method:** `toolRequestToString` (`LLMUtilities.wl`) writes a native tool call into the response text as a Simple tool call: lists and associations as compact JSON, and, for a tool with more than one parameter, each value as a `name: value` line, since a native call can leave out optional parameters or give them in any order, and values without names would be assigned in the tool's parameter order. Only the value of a tool's only parameter is written without its name.

**Tool Response Formatting:**
- `"Service"`: Tool response role is forced to `"Tool"` regardless of `ToolResponseRole`.
- Other methods: Uses the `ToolResponseRole` value.

**Stop Tokens:**

| Method | Stop Tokens |
| ------ | ----------- |
| `"Simple"` | `"\n/exec"` |
| `"Service"` | (only `$endToken`) |
| `"Textual"` / `"JSON"` | `"ENDTOOLCALL"` |
| Other/fallback | both `"ENDTOOLCALL"` and `"\n/exec"` |

When `"Service"`, also triggers the `"ServiceToolCallRetry"` base prompt component, unless `"PromptCacheOptimization"` is `True` (see [`"PromptCacheOptimization"`](prompting.md#promptcacheoptimization)).

### Model-Specific Overrides

- **`"Service"`**: Anthropic (general), AzureOpenAI, DeepSeek Chat, OpenAI (general), GPT-3.5, GPT-5 through GPT-5.3, GPT-6 and later (the `"GPT6Plus"` family), O1, O3, O4-Mini
- **`Verbatim @ Automatic`** (keeps prompt-based tools, often paired with `HybridToolMethod -> True`): Claude 2, GPT-4o, GPT-4.1, GPT-5.4 through GPT-5.6 (the `"GPT54Plus"` family, which also has gpt-6-sol, gpt-6-luna and gpt-6.1-terra), O3-Mini

### Custom Tools

With the `"Service"` method, a tool's arguments are normally written by the model as JSON, which works poorly for code and long text (escaping mistakes, see the [GPT 5.4 case study](../../model-support-examples/gpt-5-4.md)). The responses endpoint (`"RequestMethod" -> "Responses"`) also has "custom" tools, which take plain text as their input instead. For models with `"EnableCustomTools" -> True` in `$modelAutoSettings` (the `"GPT6Plus"` family, e.g. `gpt-6.2-sol`), the tools listed in `$customToolParameters` (`Tools/Common.wl`: the Wolfram Language evaluator and the notebook creation tool) are given to the service as custom tools, and the text the model writes becomes the value of the tool's single parameter (`"code"` or `"content"`).

This only changes what is exchanged with the service:

- `toCustomTools` replaces the parameter schema of these tools in the `LLMConfiguration` that is sent (`makeLLMConfiguration`), and adds the description of the parameter to the tool's description.
- `fromCustomToolRequest` converts a custom tool call to a tool call with named parameters as soon as it is received, so the response text, tool evaluation, formatting and saved chats are the same as for any other service tool call.
- These calls (and the requests of their responses) are converted back when they are sent as chat history (`prepareMessagesForLLM`): `toolStringSplit` creates the calls of earlier messages in that form (`toCustomToolCallData`) and keeps the objects for the following requests, and `toCustomToolCalls` converts the call that was just evaluated.
- Tool call examples in the system prompt show plain text input for these tools (`formatToolCallExample`).
- The [tool call label](#tool-call-labels) is the first line of the input, `label: ...`, which these conversions take out and put back.

The original JSON parameter schema is used whenever the request doesn't go to the responses endpoint (e.g. `"RequestMethod" -> "ChatCompletions"`, or when the installed `Wolfram/LLMFunctions` and `LLMConnections` paclets don't support it), and for all other models and services. For the models of the `"GPT6Plus"` family themselves that is not a working fallback: the chat completions endpoint rejects their function tools (see the [case study](../../model-support-examples/gpt-6-1-sol.md#finding-out-what-the-model-accepts)), so without the responses endpoint their tools need `"ToolMethod" -> "Simple"`.

### Tool Call Labels

The model gives each call of some built-in tools a short label, such as "Plot the time series data", which the tool call's header shows instead of "Using Wolfram Language Evaluator" (`Tools/ToolCallLabels.wl`). The `"ToolCallLabels"` base prompt asks for an imperative phrase of a few words in plain text. Its example labels are for the selected tools (at most two, in the order of `$toolCallLabelExamples` in `Prompting.wl`), so that the model isn't shown a label for a tool it doesn't have, such as web search in the Notebook Assistant ([#2064](https://github.com/WolframResearch/Chatbook/issues/2064)). A new built-in tool with `"LabelFunction" -> Automatic` needs an example there (`Tests/ToolCallLabels.wlt` checks this). Imperative labels read the same while the tool runs and after it finishes. A `(Plotting|Plotted)` syntax for both tenses was tried and dropped: Claude Sonnet 5.5 followed it for only 63% of its labels, against 100% for gpt-6.2-sol.

A tool's `"LabelFunction"` property says which tools get one:

- **`Automatic`**: the model writes the label. These are the open-ended tools, where the label says what the call is for: `"WolframAlpha"`, `"WolframLanguageEvaluator"`, `"DocumentationSearcher"`, `"WebFetcher"`, `"WebSearcher"`, `"WebImageSearcher"`, and the notebook tools `"SearchNotebook"`, `"EditInCell"` and `"WriteCells"` (`$notebookToolLabelFunctions`).
- **A function**: the label comes from what's known about the call, so the model isn't asked for one. `"ActivateSkill"` shows "Using skill <name>" (or "Reading skill file <name>:<file>" for one of the skill's other files), `"FileReader"` shows "Reading <path>", without the start of a long path, and the notebook tools `"OpenNotebook"`, `"CloseNotebook"`, `"GetOutline"`, `"ReadCells"` and `"NotebookReader"` name the notebook, e.g. "Reading cells in <title>" (see [notebook-tools.md](../../notebook-tools.md#the-tools)). The function gets `<|"Name" -> name, "Parameters" -> params|>` for a call in progress, and also `"Result"` once the call is finished (`toolCallLabelFunctionLabels`). Until then, the parameter values are as the model wrote them (strings with the `"Simple"` method, JSON values with the others), and the interpreted values after that. It gives `{inProgress, finished}`, or one label for both, or anything else for the tool's default labels. A call in progress gets its labels once, right before its tool is evaluated (`runToolCallLabels` in `evaluateToolCall`), and the pending tool call shows them (`$pendingToolCallLabels`). Until then, the header shows the default labels, also once the arguments are complete while the response streams (the `"Service"` method), so the function doesn't run while the response streams. Since a label function can depend on what's open (the notebook tools name a notebook), these labels are kept for the call's tool ID (`keepToolCallLabels`, at most 100 calls), and a finished call uses them when the label function gives no labels with the response (`finishedToolCallLabels`), as the notebook tools do. The labels are plain strings, filled into text resources such as `"FormattingToolLabelActiveReadTemplate"` ("Reading `1`") in the front end's language when the chat runs (`templatedToolCallLabels`), and in English without a front end.
- **`None`** (or no `"LabelFunction"`): the model isn't asked for a label, and the header shows the tool's default label (see below), even if the model writes a label anyway. This is for tools with a narrow scope, where a label wouldn't say more than the default one (e.g. `"DocumentationLookup"` and `"ListNotebooks"`), and for user tools, which might have a `"label"` parameter of their own. A tool with its own `"label"` parameter never gets one.

The model isn't asked for labels when they can't be shown (headless chats, `"AutoFormat" -> False` and `GenerateLLMConfiguration`), or when the [`"ToolCallLabels"`](#toolcalllabels) setting is `False`. These exclude the `"ToolCallLabels"` base prompt, which `toolCallLabelsQ` checks.

The label is only added to what the model sees, so the tools that are invoked don't have it, and LLMFunctions leaves it out of the values that a tool's function gets:

- **JSON tools** (`"Service"`, and the `$toolListing` of the prompt-based methods): an optional `"label"` parameter, first in the schema (`labelledTool`, cached for each tool, and created in the Notebook Assistant's warm-up).
- **Custom tools**: a first line `label: ...` of the text input, described in the tool's description. `fromCustomToolRequest` takes it out as a `"label"` value and `toCustomToolCallData` writes it back for the chat history (`customToolInput`).
- **`"Simple"`**: a first line `label: ...` after the command, which `parseSimpleToolCallParameterStrings` reads, so it doesn't take the place of a parameter value. The tool listing doesn't have the label, so `simpleToolLabelPrompt` names the commands that take one. Native calls with the hybrid tool method are written with that line too.
- **Examples** in the system prompt have labels in the form of the tool method, and leave them out when labels aren't used.

The header reads the label from the tool request (`requestToolCallLabel`), or while JSON arguments are streaming from the start of their text (`partialToolCallLabel`). It's kept as the forms `{ in progress, finished }` in the `"Label"` tagging rule of the tool call cell, which the `"ChatToolCall"` templates show (`toolCallLabel` in `Developer/Resources/Styles.wl`). Without a label, built-in tools have default labels in the text resources: `"FormattingToolLabelActive<tool>"` and `"FormattingToolLabelDone<tool>"`, and for tools with long arguments `"FormattingToolLabelWriting<tool>"` while they are being written (e.g. "Writing Wolfram Language code"). Other tools, cells from earlier versions, and default labels that the front end doesn't have (e.g. an older Chatbook opening a notebook saved by a newer one) show "Using <tool>" and "Used <tool>": the templates look up a default label's text resource in the "System" kernel and fall back to the template. With the `"Service"` method, the arguments don't stream into Chatbook, so the label appears once the call is complete.

### Integration Points

- **Dependencies**: Not in `$autoSettingKeyDependencies` (no dependencies on other settings), but is a dependency of `HybridToolMethod`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys`; `"ToolMethod" -> "Service"` is conditionally added by `makeLLMConfiguration`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- The global variable `$simpleToolMethod` (`CommonSymbols.wl`, set in `Formatting.wl`) tracks whether the current method is `"Simple"`.

### Preferences UI

Not exposed in the preferences UI.

## `"HybridToolMethod"`

Whether to use hybrid tool calling, combining service-level and prompt-based tool calling.

### Resolution

When `Automatic`, resolved by `hybridToolMethodQ` (`Settings.wl`):

1. Returns `False` if `ToolsEnabled` is `False`.
2. Returns `False` if `ToolMethod` is `"Service"` (hybrid is unnecessary when service-level calling is already in use).
3. Returns `True` if the model matches `$$hybridToolModel` (service is `"OpenAI"`, `"AzureOpenAI"`, or `"LLMKit"`, or the model is a plain string).
4. Returns `False` for all other models.

### Behavior

When `True`, `makeLLMConfiguration` builds the `LLMConfiguration` with `"ToolMethod" -> "Service"` and includes `LLMTool` definitions, enabling the LLM service's native tool calling API *alongside* Chatbook's prompt-based tool calling. The model receives both prompt-based tool instructions and service-level tool definitions.

When `False`, the `LLMConfiguration` omits tool definitions and relies solely on the prompt-based tool method.

### Model-Specific Overrides

- **`True`**: GPT-4o, GPT-4.1, GPT-5.4 through GPT-5.6 (the `"GPT54Plus"` family, which also has gpt-6-sol, gpt-6-luna and gpt-6.1-terra), O3-Mini (which use `ToolMethod -> Verbatim @ Automatic` to keep prompt-based tools alongside service tools)
- **`False`**: DeepSeek Reasoner, GPT-5 through GPT-5.3, GPT-6 and later (the `"GPT6Plus"` family), O1, O3, O4-Mini (which use pure `"Service"` tool method or have limited tool support)

### Integration Points

- **Dependencies**: Depends on `"Model"`, `"ToolsEnabled"`, and `"ToolMethod"` (declared in `$autoSettingKeyDependencies`).
- **LLM passthrough**: Not in `$llmConfigPassedKeys`, but indirectly controls whether `LLMConfiguration` includes `"ToolMethod" -> "Service"` and `"Tools"`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolOptions"`

Per-tool option overrides as a nested `Association` mapping tool names to their option associations.

### Default Value

The default `$DefaultToolOptions` (`Tools/Common.wl`) provides options for five tools:

| Tool | Options |
| ---- | ------- |
| `"WolframAlpha"` | `"DefaultPods" -> False`, `"FoldPods" -> False`, `"MaxPodByteCount" -> 1000000` |
| `"WolframLanguageEvaluator"` | `"AllowedExecutePaths" -> Automatic`, `"AllowedReadPaths" -> All`, `"AllowedWritePaths" -> Automatic`, `"AppendURIPrompt" -> False`, `"EvaluationTimeConstraint" -> 60`, `"Method" -> Automatic`, `"PingTimeConstraint" -> 30` |
| `"WebFetcher"` | `"MaxContentLength" -> 12000` |
| `"WebSearcher"` | `"AllowAdultContent" -> Inherited`, `"Language" -> Inherited`, `"MaxItems" -> 5`, `"Method" -> "Google"` |
| `"WebImageSearcher"` | (same keys as `"WebSearcher"`) |

The default is defined with delayed evaluation (`:>`) in `$defaultChatSettings`, so it evaluates `$DefaultToolOptions` fresh each time.

### Implementation

During chat processing, `resolveTools` (`Tools/Common.wl`) assigns the resolved value to the `$toolOptions` global variable. Individual tool option values are accessed at runtime through `toolOptionValue[toolName, key]` (`Tools/ToolOptions.wl`), which checks `$toolOptions` first and falls back to `$DefaultToolOptions`.

Tool implementations use this to read their configuration: e.g., `Sandbox.wl` reads `"EvaluationTimeConstraint"`, `"Method"`, `"AllowedReadPaths"`, `"AllowedWritePaths"`, `"AllowedExecutePaths"`, `"AppendURIPrompt"`, and `"PingTimeConstraint"` for `"WolframLanguageEvaluator"`; `WolframAlpha.wl` reads `"DefaultPods"`, `"FoldPods"`, and `"MaxPodByteCount"`; `WebFetcher.wl` reads `"MaxContentLength"`.

The `"WolframLanguageEvaluator"` tool evaluates each top-level expression in its code as a separate input, like an interactive kernel session: CodeParser splits the code without creating symbols, and each input is parsed in the evaluator kernel right before it's evaluated, with its own `In`/`Out` line. `"EvaluationTimeConstraint"` applies to the whole tool call, and evaluation stops at the first input that exceeds the remaining time. Code that was folded with an [`<Iconize>` tag](../../cell-syntax.md#iconized-expressions) (see the `"CodeFolding"` base prompt component) is evaluated as the code inside, also by `WolframLanguageToolEvaluate`.

### Programmatic Access

Users can modify tool options via `SetToolOptions` (exported in `Main.wl`):

```wl
(* Global override *)
SetToolOptions["WolframLanguageEvaluator", "EvaluationTimeConstraint" -> 120]

(* Notebook-scoped override *)
SetToolOptions[notebookObj, "WebSearcher", "MaxItems" -> 10]

(* Reset to defaults *)
SetToolOptions["WolframAlpha", Inherited]
```

Options are stored in `{TaggingRules, "ChatNotebookSettings", "ToolOptions", toolName, optionKey}`.

### Chat Mode Overrides

NotebookAssistance mode (`ShowNotebookAssistance.wl`) sets `"WolframLanguageEvaluator" -> <|"AppendURIPrompt" -> True, "Method" -> "Session"|>`. With this method (or `None`), the evaluator runs code in the user's kernel, so the model gets a version of the tool whose description says so (`sessionEvaluatorTool` in `Tools/DefaultToolDefinitions/WolframLanguageEvaluator.wl`). The selected tools stay the same, so `"ToolMethod"` resolves as usual.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Model-specific overrides**: None in `$modelAutoSettings`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally by Chatbook to configure tool behavior).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- Not listed in `$usableChatSettingsKeys` or the `ChatPreferences` tool definition.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolSelectionType"`

Per-tool override that controls whether a tool is enabled globally (for all personas), disabled globally, or left to per-persona selection.

### Accepted Values

The value is an `Association` mapping tool canonical names (strings) to one of three values:

- **`All`** — tool is always enabled regardless of persona
- **`None`** — tool is never enabled regardless of persona
- **`Inherited`** — tool enablement is determined per-persona via the `"ToolSelections"` setting

When a tool's canonical name is absent from the association, it behaves as `Inherited`. The default empty association (`<||>`) means all tools default to per-persona selection behavior.

### Implementation

Used by `selectTools` (`Tools/Common.wl`) during tool resolution: `getToolSelectionTypes` retrieves this setting and filters it to keys present in `$AvailableTools`. Tools with selection type `All` are added to the selected tool set unconditionally (unioned with per-persona selections), while tools with selection type `None` are removed unconditionally (even if selected by the persona).

When a per-persona checkbox is toggled manually in the Tool Manager, the `ToolSelectionType` for that tool is automatically unset (reverting to `Inherited`), since explicit per-persona selections supersede the global override.

Used by `enableTool` (`ResourceInstaller.wl`) to set a newly installed tool's selection type to `All`, making it immediately available. Used by `deleteTool` (`ToolManager.wl`) to clean up the selection type when a tool is uninstalled.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Model-specific overrides**: None in `$modelAutoSettings`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally to determine the active tool set).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- Not listed in `$usableChatSettingsKeys`, `$popOutSettings`, or `$modelInheritedLists`.

### Preferences UI

Exposed via the Tool Manager (`ToolManager.wl`) as a `PopupMenu` per tool row with three options: "Enabled by persona" (`Inherited`), "Never" (`None`), and "Always" (`All`). The Tool Manager also provides a clear/reset button that unsets both `"ToolSelections"` and `"ToolSelectionType"` for a given tool. In the cloud UI, `cloudToolEnablePopup` (`PreferencesContent.wl`) provides a similar popup.

## `"ToolCallFrequency"`

Controls how often the LLM should use tools.

### Accepted Values

`Automatic` or a number between `0` and `1`.

### Resolution

When `Automatic`, no tool frequency preference prompt is injected into the system message.

When set to a numeric value, `makeToolPreferencePrompt` (`Tools/Common.wl`) injects a "User Tool Call Preferences" section into the system prompt. The frequency value is scaled to a percentage and mapped to one of six explanation levels:

| Level | Frequency | Instruction |
| ----- | --------- | ----------- |
| 0 | 0% | "Only use a tool if explicitly instructed" |
| 1 | ~20% | "Avoid using tools unless necessary" |
| 2 | ~40% | "Only use tools if it will significantly improve quality" |
| 3 | ~60% | "Use tools whenever appropriate" |
| 4 | ~80% | "Use tools whenever there's even a slight chance of improvement" |
| 5 | 100% | "ALWAYS make a tool call in EVERY response" |

Setting this to a non-positive value (`0` or negative) causes `ToolsEnabled` to resolve to `False`, effectively disabling all tools.

### Integration Points

- **Dependencies**: The `ToolsEnabled` setting declares a dependency on `ToolCallFrequency` in `$autoSettingKeyDependencies`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally to generate the preference prompt).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **ChatPreferences tool**: Listed as a `Restricted["Number", {0, 1}]` parameter, allowing the LLM itself to adjust this setting.

### Preferences UI

Exposed in the preferences UI (`PreferencesContent.wl`) as a popup menu (Automatic/Custom) with a slider from "Rare" to "Often" when "Custom" is selected; selecting "Custom" defaults the frequency to `0.5`. Also exposed in the advanced chat UI (`UI.wl`) as a slider with an option to reset to `Inherited`.

## `"ToolCallLabels"`

Whether the model writes the [labels](#tool-call-labels) shown in the headers of its tool calls, such as "Plot the time series data".

### Accepted Values

- **`Automatic`** (default): the model's default in `$modelAutoSettings` (`Settings.wl`), or `True` if it has none.
- **`True`**: the tools with `"LabelFunction" -> Automatic` get a label from the model, unless the response isn't formatted in a notebook (headless chats and `"AutoFormat" -> False`).
- **`False`**: the model isn't asked for labels: the tool schemas have no `"label"` parameter, custom tools and the `"Simple"` method have no `label: ` line, the `"ToolCallLabels"` base prompt is left out, and the examples have no labels. Tool calls show their default labels instead (e.g. "Searched the web", or "Using <tool>" for tools without one), also when the model writes a label anyway (e.g. copied from earlier calls in the chat). Tools with a label function (e.g. `"FileReader"`) keep their labels, which don't come from the model.

### Resolution

`resolveAutoSetting0` (`Settings.wl`) resolves `Automatic` to the model's `"ToolCallLabels"` entry in `$modelAutoSettings`, or to `True`. `resolveAutoSettings` then adds `"ToolCallLabels"` to `$excludedBasePrompts` when the setting isn't `True`, the same as `"ExcludedBasePrompts" -> {"ToolCallLabels"}`. The code that writes the prompts and tool schemas checks it with `toolCallLabelsQ`. The handlers of a chat's requests keep its `$excludedBasePrompts` (`chatHandlers` in `SendChat.wl`), since the async tool loop of auto assist and `WidgetSend` requests tool responses from them, outside the chat state.

### Integration Points

- **LLM passthrough**: Not in `$llmConfigPassedKeys`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so a persona can set it.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolCallRetryMessage"`

Whether to append a retry-guidance system message after each tool response.

### Resolution

When `Automatic`, resolved by `toolCallRetryMessageQ` (`Settings.wl`), which delegates to `llmKitQ`: returns `True` if the session uses LLMKit authentication (i.e., `Authentication` is `"LLMKit"`, or the model's `"Service"` or `"Authentication"` is `"LLMKit"`), `False` otherwise.

### Behavior

When `True`, `makeToolResponseMessage` (`SendChat.wl`) appends `$toolCallRetryMessage` — a system message with `"HoldTemporary" -> True` containing: *"IMPORTANT: If a tool call does not give the expected output, ask the user before retrying unless you are ABSOLUTELY SURE you know how to fix the issue."* The `"HoldTemporary"` flag means this message is included in the current request but not persisted in the conversation history.

When `"PromptCacheOptimization"` is `True`, the same instructions are the `"ToolCallRetry"` base prompt component in the system prompt instead (see `needsSettingsBasePrompts` in `ChatMessages.wl`).

### Model-Specific Overrides

- **`False`**: GPT-4.1, GPT-5 (and GPT-5.1/GPT-5.2 via inheritance)

### Integration Points

- **Dependencies**: Depends on `"Authentication"` and `"Model"` (declared in `$autoSettingKeyDependencies`).
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally to control tool response message construction).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolExamplePrompt"`

Specifies the tool example prompt included in the system prompt to demonstrate tool usage patterns to the LLM.

### Accepted Values

- **`Automatic`** — generates examples from `$fullExamples` (`Tools/Examples.wl`) using the `ToolCallExamplePromptStyle`
- **`None`** — no example prompt is included
- **Custom template** — any value matching `$$template` (`_String`, `_TemplateObject`, `_TemplateExpression`, `_TemplateSequence`) is used directly

### Resolution

When `Automatic`, resolved by `chooseToolExamplePromptSpec` (`Settings.wl`), which delegates to `autoToolExamplePromptSpec` based on the model's service — currently returns `Automatic` for all services. The example prompt is generated by `getToolExamplePrompt` (`Tools/Common.wl`) as part of `makeToolPrompt`, which assembles the full tool prompt from five components: tool pre-prompt, tool listing, tool example prompt, tool post-prompt, and tool preference prompt.

If `ToolCallExamplePromptStyle` is `None`, the example prompt is also omitted.

### Model-Specific Overrides

- **`None`**: Claude 3 (Anthropic Claude3 family)
- **`Automatic`**: Claude 3.7 Sonnet (overriding the inherited `None` from Claude 3)

### Persona Overrides

Personas can provide a `ToolExamplePrompt` file (`.md`, `.txt`, `.wl`, `.m`, or `.wxf`) in their LLM configuration directory, loaded by the persona system (`Personas.wl`).

### Integration Points

- **Dependencies**: Depends on `"Model"` (declared in `$autoSettingKeyDependencies`).
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally for tool system prompt construction).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolCallExamplePromptStyle"`

Style of chat message templates used for tool call example prompts in the system prompt.

### Accepted Values

`"Basic"`, `"ChatML"`, `"XML"`, `"Instruct"`, `"Phi"`, `"Llama"`, `"Gemma"`, `"Nemotron"`, `"DeepSeekCoder"`, `"Zephyr"`, `"Boxed"`, `None`, or `Automatic`.

### Resolution

When `Automatic`, resolved based on service and model family (e.g., OpenAI/AzureOpenAI -> `"ChatML"`, Anthropic -> `"XML"`, local models use family-specific templates). `None` when tools are disabled.

Also determines style-specific stop tokens (see `"StopTokens"` in [LLM Parameter Settings](llm-parameters.md)).

### Integration Points

- **Dependencies**: Depends on `"Model"` and `"ToolsEnabled"` (declared in `$autoSettingKeyDependencies`).
- **Implementation**: Defined in `Tools/Examples.wl`; used by `getToolExamplePrompt` in `Tools/Common.wl`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolResponseRole"`

The message role assigned to tool response messages sent back to the LLM.

### Accepted Values

`Automatic`, `"System"`, `"User"`, or `"Tool"`.

### Resolution

When `Automatic`, model-specific overrides in `$modelAutoSettings` are used first. Otherwise, `chooseToolResponseRole` (`Settings.wl`) resolves it to `"User"` when `"RequestMethod"` is `"Responses"`, and to `"System"` for other request methods. When `ToolMethod` is `"Service"`, it stays `Automatic`, since the role is forced to `"Tool"` regardless of this setting's value.

### Implementation

Used by `makeToolResponseMessage` (`SendChat.wl`) to set the `"Role"` key. The role also affects message formatting:

- `"User"`: Content is wrapped in `<tool_response>...</tool_response>` tags.
- `"SystemTags"` style active (via `ToolResponseStyle`): Content is wrapped in `<system>...</system>` tags.
- Otherwise: Response content is used as-is.

### Model-Specific Overrides

- **`"User"`**: Anthropic Claude 2, DeepSeek Reasoner, all MistralAI models, TogetherAI Reasoner, local models (Qwen, Nemotron, Mistral)

### Integration Points

- **Dependencies**: `"RequestMethod"` and `"ToolMethod"` in `$autoSettingKeyDependencies`.
- **Model-specific overrides**: As listed above.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally for tool response message construction).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"ToolResponseStyle"`

Controls how tool response content is wrapped/formatted before being sent back to the LLM.

### Accepted Values

`Automatic`, `"SystemTags"`, or other style strings.

### Implementation

Used by `makeToolResponseMessage0` (`SendChat.wl`):

- **`"SystemTags"`**: Content is wrapped in `<system>...</system>` tags; role defaults to `"System"`.
- **`ToolResponseRole` is `"User"`**: Content is wrapped in `<tool_response>...</tool_response>` tags.
- **`Automatic` / other**: Response content is used as-is.

Note: `"SystemTags"` takes priority over `"User"` role — if both apply, the `"SystemTags"` pattern matches first.

### Model-Specific Overrides

- **`"SystemTags"`**: MistralAI (paired with `ToolResponseRole` -> `"User"`)
- No global default in `$modelAutoSettings[Automatic, Automatic]`, so `Automatic` is the effective default for most models.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally for tool response formatting).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"SplitToolResponseMessages"`

Whether to split tool responses into separate messages.

### Resolution

When `Automatic`, resolved to `False` (model default). Enabled for Anthropic models as a workaround.

### Integration Points

- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"MaxToolResponses"`

Maximum number of tool responses allowed per chat turn before the tool-calling loop is stopped.

### Default Value

`Automatic`, which `autoMaxToolResponses` (`Settings.wl`) resolves to `25` when `"PromptCacheOptimization"` is `True` and to `5` otherwise. With prompt cache optimization, the request after each tool call can reuse the cached prompt prefix of the one before it, which makes more tool calls per turn affordable.

### Implementation

During each chat turn, the `$toolCallCount` global variable (`CommonSymbols.wl`) is incremented each time the LLM makes a tool call (`SendChat.wl`), initialized to `0` via `ChatState.wl`. The `sendToolResponseQ` function (`SendChat.wl`) checks whether to continue the tool-calling loop: if `$toolCallCount > n` (where `n` is the `MaxToolResponses` value), it returns `False`, stopping the chat via `throwTop @ StopChat @ cell`.

Note: the comparison uses `>` (not `>=`), so the LLM can make up to `n + 1` tool calls before being stopped, and the result of the last one is not sent back, which leaves the response without an answer.

With the responses endpoint (`"RequestMethod" -> "Responses"`), the response to the `n`-th tool call is therefore followed by a hint that tells the model to answer with the results it has instead of calling another tool (`lastToolResponseMessage` in `SendChat.wl`, a user role message that is only part of that request). Other endpoints don't get the hint, since services differ in which messages they accept after a tool's output.

### Chat Mode Overrides

When any of the [notebook tools](#notebook-tools) is selected, `resolveTools` raises it to at least `20` (`$notebookToolResponses` in `Tools/Common.wl`), since one notebook edit takes several tool calls; a larger value is kept.

### Integration Points

- **Dependencies**: `"PromptCacheOptimization"` in `$autoSettingKeyDependencies`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally to control the tool-calling loop).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.
- **Notebook conversion**: Listed in `$popOutSettings` (`ConvertChatNotebook.wl`).

### Preferences UI

Not exposed in the preferences UI.

## `"SendToolResponse"`

Whether to send tool responses back to the LLM for further processing.

### Behavior by Value

- **`False`**: The tool still executes and its output is displayed, but the result is not sent back to the LLM for a follow-up response. The `sendToolResponseQ` function returns `False`, ending the chat turn via `throwTop @ StopChat @ cell`.
- **`Automatic`** (default): Tool responses are sent back unless the tool itself signals that it is terminal — individual tools can include `"SendToolResponse" -> False` in their output data, and the `terminalToolResponseQ`/`terminalQ` functions (`SendChat.wl`) detect this to stop the loop for that specific tool call.

### Dependent Settings

Affects `OpenToolCallBoxes` via `$autoSettingKeyDependencies`: when `SendToolResponse` is `False`, `openToolCallBoxesQ` returns `True`, causing tool call boxes to be expanded so the user can see the tool output directly (since it won't be summarized by the LLM).

### Integration Points

- **Dependencies**: None for this setting, but `"OpenToolCallBoxes"` depends on it.
- **Model-specific overrides**: None in `$modelAutoSettings`.
- **LLM passthrough**: Not in `$llmConfigPassedKeys` (used internally to control the tool-calling loop).
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.

## `"EndToken"`

End-of-turn token that signals the LLM has finished its response.

### Default Value

Model default: `"/end"`. Some models use `None` (e.g., GPT-4.1). The resolved value is stored in the `$endToken` global variable (`CommonSymbols.wl`).

### Implementation

Used in three ways:

1. **Base prompt instruction**: The `"EndTurnToken"` base prompt component (`Prompting.wl`) adds `"* Always end your turn by writing /end."` to the system prompt when `$endToken` is a non-empty string. The related `"EndTurnToolCall"` component adds `"* If you are going to make a tool call, you must do so BEFORE ending your turn."`.

2. **Stop tokens**: `$endToken` is included in stop sequences via `methodStopTokens` (`Settings.wl`):
   - `"Textual"` / `"JSON"`: `{"ENDTOOLCALL", $endToken}`
   - `"Service"`: `{$endToken}`
   - `"Simple"`: `{"\n/exec", $endToken}`

3. **Tool call example templates**: `Tools/Examples.wl` uses `$endTokenString` (which prepends `"\n"` to `$endToken`) in assistant message templates across all example styles to show the LLM how to end its turn.

When `None` or empty, the end token is omitted from prompts, stop sequences, and example templates. After receiving a response, `trimStopTokens` in `SendChat.wl` removes stop tokens (including the end token) from the output. For models that don't support stop tokens, these stop sequences (including the end token) are emulated client-side instead (see `"StopTokens"` in [LLM Parameter Settings](llm-parameters.md)).

### Model-Specific Overrides

- **`None`**: GPT-4.1
- All other models use the default `"/end"`.

### Integration Points

- **Dependencies**: None in `$autoSettingKeyDependencies`.
- **Persona inheritance**: Not listed in `$nonInheritedPersonaValues`, so it is inherited from persona configurations.

### Preferences UI

Not exposed in the preferences UI.
