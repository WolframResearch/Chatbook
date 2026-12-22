# AGENTS.md

This file provides guidance to AI agents (Claude Code, Cursor, etc.) when working with code in this repository.

## Project Overview

Chatbook (`Wolfram/Chatbook`) is a Wolfram Language paclet that adds LLM-powered notebook support to Wolfram. It integrates chat-based AI interactions directly into Wolfram notebooks, with tool use, prompt augmentation, persona management, and sandboxed code evaluation.

- **Language**: Wolfram Language (`.wl` files)
- **Requires**: Wolfram Engine 15.0+
- **Primary Context**: ``Wolfram`Chatbook` ``
- **License**: MIT

## Development

Always use the WolframLanguageContext tool when working with Wolfram Language code to ensure that you are aware of the latest documentation and other Wolfram resources.

When you make nontrivial changes to paclet source code, you should also write and run tests for the changes you made using the TestReport tool and check the updated files (including test files) with the CodeInspector tool. Avoid writing tautological or low-signal tests.

If you need to test changes in the WolframLanguageEvaluator tool, you'll first need to evaluate:
```wl
PacletDirectoryLoad[ "path/to/Chatbook" ];
Get[ "Wolfram`Chatbook`" ]
```

Don't end the directory with a path separator (`"path/to/Chatbook/"`, or the result of `DirectoryName[ file, 2 ]`). Because of a PacletManager bug, `PacletDirectoryLoad` then saves the directory in the paclet manager's startup data, and every new kernel of that Wolfram version loads Chatbook from it until `PacletDataRebuild[ ]` is evaluated in a new kernel (#2025). Use `FileNameDrop[ file, -2 ]` to get the repository directory from a file in it.

Use fully qualified names for Chatbook symbols in the WolframLanguageEvaluator tool to avoid accidental shadowing with the global context.

Note: Using the TestReport tool is much more reliable for testing code changes.

If you've previously built an MX file for the paclet, you should delete it before testing your changes. You can find it in `Source/Chatbook/64Bit/Chatbook.mx`.

If a symbol appears to be undefined when you expected otherwise, check to see if it's in a different context than you expected:

```wl
Names[ "*`nameOfSymbol" ]
```

## Performance

Chat responsiveness is a requirement, not an optional optimization. The most sensitive moments are opening the Notebook Assistant and the first chat input in a fresh kernel: that is when users notice delays, and when cold costs (loading resources, building caches, first front end calls) add up. The performance work in #1691–#1736 made the assistant window usable about 1 s after opening instead of 7–10 s, and the first answer token arrive about 5 s sooner; it also removed most of the per-chunk and idle overhead. Don't give these gains back.

- **Only add latency when it's unavoidable.** A change that adds work before the request is sent, for every streamed chunk, after the answer, or to the first chat in a session must be necessary. Its PR must say what it costs, measured cold (first chat after a kernel start) and warm, and why the work can't be avoided, deferred or cached.
- **Keep work off the first-chat path.** Load resources lazily, or in the assistant's warm-up (`initializeWorkspaceChat` in `ChatModes/UI.wl`, which runs after the input field is usable) instead of when the user sends. Never block the window or its input on the warm-up.
- **Don't wait for work the answer doesn't need.** Things like chat titles run in the background, not before the first token or while the stop button is showing.
- **Streaming handlers run for every chunk.** Keep their work proportional to the new text, not to the whole response, and avoid front end calls per chunk.
- **UI code must stay cheap while idle and on every interaction.**
  - Give a `Dynamic` an explicit `TrackedSymbols`. With the default, it re-runs whenever a Chatbook global it reads changes, which happens on every Chatbook call.
  - Don't put animated content (spinners, progress indicators) in a hidden `PaneSelector` default pane; the front end keeps animating it.
  - Keep typing, hovering and drawing free of kernel round trips, full `CurrentChatSettings` resolutions and scans of every open notebook.
- **Bound every cache that lives for the session.**
- **Measure before and after.** Use the `LogChatTiming` entries (`$ChatTimingData`), the `"TimeToFirstToken"` handler argument, and front end runs with the drive-frontend skill: a fresh front end per run, compared against main.
- **Keep the tests that guard these properties.** Tests such as `NotebookAssistanceWindow.wlt`, `TimeToFirstToken.wlt`, `StreamingDisplay.wlt`, `DynamicSplit.wlt`, `WorkspaceChatInputCell.wlt`, `NotebookFocus.wlt` and `SaveChat.wlt` check them. Don't weaken or delete them to make a change pass.

## Common Commands

```shell
# Build optimized MX (compiled binary) for package code
wolframscript -f Scripts/BuildMX.wls

# Build the full paclet (includes code check, MX build, unformatting)
wolframscript -f Scripts/BuildPaclet.wls

# Build paclet with specific options
wolframscript -f Scripts/BuildPaclet.wls --check=false --snippets=false --install=true

# Run tests (builds first if needed)
wolframscript -f Scripts/TestPaclet.wls

# Format/unformat notebook files
wolframscript -f Scripts/FormatFiles.wls
wolframscript -f Scripts/UnformatFiles.wls

# Check paclet integrity
wolframscript -f Scripts/CheckPaclet.wls

# Regenerate vector database/snippet download metadata (run after bumping a vector DB or snippet version)
wolframscript -f Scripts/UpdateDownloadMetadata.wls
# Check only (no downloads; non-zero exit if out of date). Use -c in Windows PowerShell, which drops "--" arguments.
wolframscript -f Scripts/UpdateDownloadMetadata.wls --check
```

## Architecture

### Package Loading

The entry point is `Source/Chatbook/Chatbook.wl`, which either loads the pre-compiled MX file (`Source/Chatbook/64Bit/Chatbook.mx`) for fast startup or falls back to loading source via ``Get["Wolfram`Chatbook`Main`"]``. The MX file is rebuilt with `Scripts/BuildMX.wls`.

### Startup Ordering

PacletInfo.wl defines three kernel extensions loaded in order:
1. ``Wolfram`Chatbook`BeginStartup` `` (`Source/Startup/Begin/`) — pre-initialization
2. ``Wolfram`Chatbook` `` (`Source/Chatbook/`) — main package
3. ``Wolfram`Chatbook`EndStartup` `` (`Source/Startup/End/`) — cleanup, removes contexts from `$ContextPath`

### Source Organization (`Source/Chatbook/`)

- **Main.wl** — Public symbol declarations (the API surface)
- **Common.wl** — Shared utilities, error handling primitives, pattern definitions
- **CommonSymbols.wl** — Symbol declarations shared across subpackages
- **SendChat.wl** — Core chat message sending logic
- **Serialization.wl** — Chat data serialization/deserialization
- **ChatMessages.wl** / **ChatState.wl** — Message history and session state
- **Settings.wl** — User preferences management; **PreferencesContent.wl** — preferences UI
- **Sandbox.wl** — Sandboxed Wolfram Language evaluation for LLM-generated code
- **Storage.wl** — Persistent chat storage; **SearchChats.wl** / **Search.wl** — search
- **Models.wl** — LLM model definitions and family classification
- **Prompting.wl** — Base prompt component management and on-demand prompt system
- **PromptCache.wl** — Prompt cache optimization (the `"PromptCacheOptimization"` setting): turn records that keep messages added to a chat turn (prompt generator results, base prompt hints, notebook context) the same in later requests
- **Compaction.wl** — Context compaction (the `"ContextCompaction"` setting): summarizing a conversation that takes up too much of the context window, and sending the summary in place of what it covers
- **Personas.wl** / **PersonaManager.wl** — LLM persona (system prompt) management
- **Reasoning.wl** — Reasoning summaries and signatures from the Responses API (`"RequestMethod" -> "Responses"`): the `<think type='summary' id='...'>` string representation, stream conversion, and replacing summaries with signatures in outgoing messages
- **Skills.wl** — Agent skills (`LLMSkill`): `SKILL.md` parsing, the `"Skills"` setting, the skills catalog prompt, and the `ActivateSkill` tool
- **UI.wl** — Chat UI components; **Actions.wl** — User actions
- **CreateChatNotebook.wl** / **ConvertChatNotebook.wl** — Notebook creation/conversion

**Subdirectories:**
- **CellSyntax/** — The syntax that shows cells to an LLM and reads them back (see [cell-syntax.md](docs/cell-syntax.md)): `ExactBodies.wl` (the cell bodies that `CellToString` writes with `"PreserveBoxes"`) and `CellsFromString.wl` (`cellsFromString`, which reads the syntax). `Serialization.wl` loads the two files, which share its ``Wolfram`Chatbook`Serialization`Private` `` context
- **ChatModes/** — Chat mode extensions (Evaluate, UI, Context, NotebookAssistance, ContentSuggestions)
- **Formatting/** — LLM response formatting for notebook display (`Formatting.wl` loads the other files, which share its ``Wolfram`Chatbook`Formatting`Private` `` context)
- **PromptGenerators/** — Prompt augmentation (RelatedDocumentation, WolframAlpha queries, VectorDatabases, NotebookChunking)
- **Tools/** — LLM tool definitions (WolframLanguageEvaluator, WebSearcher, WebFetcher, DocumentationSearcher, WolframAlpha, NotebookReader, etc.); the AI Assistant's notebook editing tools are implemented in `Tools/NotebookTools.wl` and registered in `Tools/DefaultToolDefinitions/NotebookTools.wl` (see [notebook-tools.md](docs/notebook-tools.md)); `Tools/ToolCallLabels.wl` has the labels that the model gives tool calls, shown in their headers (see [tools.md](docs/settings/setting-groups/tools.md#tool-call-labels))
- **ACP/** — The ACP window (`ShowNotebookAssistance[..., "ACPWindow"]`): a notebook-assistance-style window that drives an external coding agent (OpenCode) through the Agent Client Protocol via the ACPLink paclet, on this computer or on another one over ssh (the `"SSHSettings"` setting, "remote mode"). State.wl (stores, isolation, scheduling, ACPLink loading), Transcript.wl (pure turn model, titles, labels), Rendering.wl (live/final boxes, permission panel, error view), Agents.wl (the built-in agents: OpenCode, Antigravity, Claude, Codex; the agent's command line, OpenCode config, the remote agent's ssh command), AgentConfig.wl (the agents on this computer: the user's configuration file with custom agents, effective definitions, status for menus), AgentSetup.wl (installing the Claude and Codex ACP adapters with npm, and a private Node.js when needed), AgentIcons.wl (the agents' icons), AgentsWindow.wl (the Agents window: the agents with their status, setting one up, editing, registering and removing agents), SSH.wl (remote mode's pure contracts: the `"SSHSettings"` setting and its accessors, host identity, the ssh command, remote path helpers, the agent's launch script and markers, classification of ssh's errors), Connection.wl (connection/session lifecycle, the remote launch), Git.wl (git backend of "Review changes": async process runner, change sets, the window's git summary, git over ssh), Remote.wl (one-shot remote operations: one ssh connection and one sh script per operation, the READY handshake, the ACPR1 framed output, folder listings, the host failure latch), Review.wl ("Review changes": the toolbar button, the review window listing the uncommitted changes with their diffs, file icons), PermissionDetails.wl (the permission details window: the whole diff, command or script of a pending permission request, opened by the permission panel's "View full ..." link), Sessions.wl (the agent's saved sessions: listing, restoring a session with its history, new session in a folder, delete; the Sessions window), FolderPicker.wl (the remote folder picker of remote windows), MCP.wl (the MCP server that offers the agent the Notebook Assistant's tools: the notebook tools, the evaluator in the user's kernel session, documentation search, Wolfram|Alpha; each call run with its window's chat, its edits shown as in an assistant chat; AgentTools' `StartMCPSocketServer` on 127.0.0.1, loaded on demand (`AGENTTOOLS_DIRECTORY` for a checkout), offered to local windows' agents in `"mcpServers"` with a per-connection bearer token, OpenCode's "ask" rule for the evaluator (not for the edit tools, whose edits the user reviews afterwards), the `"ACPMCPServer"` setting, the queue whose tool calls run on the main link through a hidden notebook's queued button, the server's idle stop and file descriptor guard, the documentation catalog that a message gets for the model as the Notebook Assistant's RelatedDocumentation, with its warm-up), Attachments.wl (message attachments: the draft and its chips, the "+" menu, the safe notebook reader and its markdown, prompt blocks with `<attachment>` wrappers, image re-encoding and caps, replay parsing, user-cell chips), PromptNotebook.wl (the pop-out prompt notebook: opening and placement, docked cell and target, Send as a main link job, status, owner close and kernel-restart recovery), UI.wl (window, toolbar, input cell, finalization, host switches). See [acp-window.md](docs/acp-window.md)

### Error Handling Pattern

The codebase uses a structured exception system defined in `Common.wl`:
- `catchTop` / `catchTopAs` — Top-level error catching for public API functions
- `catchMine` — Catches errors from the current function
- `throwFailure` / `throwInternalFailure` — Throws structured `Failure` objects
- `messageFailure` — Creates failure objects with message formatting
- `beginDefinition` / `endDefinition` / `endExportedDefinition` — Function definition guards

### LLM Personas

Ten built-in personas in `LLMConfiguration/Personas/`: AgentOne, AgentOneCoder, Birdnardo, CodeAssistant, CodeWriter, NotebookAssistant, PlainChat, RawModel, Wolfie, WolframAlpha. Each has its own system prompt and configuration.

### Stylesheet

The Chatbook notebook stylesheet (`FrontEnd/StyleSheets/Chatbook.nb`) is generated programmatically:
1. Edit style definitions in `Developer/Resources/Styles.wl`
2. Load `Developer/StylesheetBuilder.wl`
3. Evaluate `BuildStylesheets[]`, which builds `Chatbook.nb`, `Wolfram/WorkspaceChat.nb` and `FrontEnd/Assets/Extensions/CoreExtensions.nb` (`BuildChatbookStylesheet[]` only builds `Chatbook.nb`)

UI colors are `LightDarkSwitched` pairs looked up by name with `color["Name"]` (`Source/Chatbook/ColorData.wl`). There is one set of stylesheets and front end resources (in `FrontEnd/`) for both light and dark mode. Front end expression resources (`FrontEnd/TextResources/ChatbookResources.tr`) are built from `Developer/Resources/FrontEndResources` and `Developer/Resources/Icons` with `WriteTextResource[All]` from `Developer/FrontEndResourceBuilder.wl`.

### Assets

- `.wxf` files — Serialized Wolfram expressions (icons, display functions, syntax data)
- `Assets/Snippets/Streamable/` — Documentation snippets downloaded during build (not in repo)
- `Assets/Tokenizers/` — Token counting resources
- `Assets/AIAssistant/` — AI assistant configurations
- `Assets/CellDiff/` — CellDiff's notebook comparison (a copy of the FE repository's `docs/CellDiff`; keep it in sync, see [notebook-tools.md](docs/notebook-tools.md#snapshots-the-front-end-and-celldiff) for the change that only our copy has), used to show the notebook tools' edits, declared as the `"CellDiff"` asset in PacletInfo.wl
- `Assets/ACPInstructions.md` — The ACP window's instructions for the agent's model (how the window formats replies, Wolfram Language style), which a local OpenCode gets in its config's `"instructions"`, declared as the `"ACPInstructions"` asset in PacletInfo.wl
- `Assets/RemoteScripts/` — The sh scripts that the ACP window's remote mode runs on the remote machine (`prelude.sh`, `git.sh`, `list.sh`), declared as the `"RemoteScripts"` asset in PacletInfo.wl; `.gitattributes` keeps them LF (dash rejects CRLF)
- `AgentTools/AgentSkills/` — Built-in agent skills (`<name>/SKILL.md` plus supporting files), outside of `Assets/`: `AgentTools/` is the directory of the `"AgentTools"` extension in PacletInfo.wl, which offers the skills it lists to other AI apps

## Code Conventions

- Source files use cell markers like `(* ::Section::Closed:: *)` for organization
- Private symbols go in `` `Private` `` context via ``Begin["`Private`"]`` / `End[]`
- Code analysis directives: `(* :!CodeAnalysis::BeginBlock:: *)` to suppress specific warnings
- Pattern variables use `$$` prefix for reusable patterns (e.g., `$$chatInputStyle`, `$$string`)
- Build scripts use ``Wolfram`PacletCICD` `` for CI/CD utilities
- New strings in `FrontEnd/TextResources/*/ChatbookStrings.tr` get the English text in every language file. Don't translate them: the localization team does translations

## Code style and review

Code review is the bottleneck, so simple and reviewable beats complete:

- Prefer the smaller design. Do not chase edge cases that are unlikely in practice; note them as a comment instead.
- After making changes, consider whether it's more complicated than it needs to be. Try to simplify when appropriate.
- A good PR that gets merged is better than a perfect one that never gets reviewed because it's too large or complex.

## Writing and Running Tests

Use the TestReport MCP tool to run tests.

Always review [testing.md](docs/testing.md) for detailed instructions before modifying or adding tests.

## CI/CD

GitHub Actions workflows in `.github/workflows/`:
- **Build.yml** — PR validation: build + test (wolframengine:15.0.0 Docker container)
- **Release.yml** — Publish to Wolfram Paclet Repository on push to `release/paclet`
- **IncrementPacletVersion.yml** — Auto-increments version in PacletInfo.wl on main branch pushes

## Documentation

Developer documentation lives in the `docs/` directory:

- **[adding-model-support.md](docs/adding-model-support.md)** — Guide for adding support for new LLM models
- **[model-support-examples/](docs/model-support-examples/)** — Real-world case studies (e.g., GPT 5.4)
- **[settings/](docs/settings/)** — Complete settings reference with per-group documentation
- **[acp-window.md](docs/acp-window.md)** — The ACP window (agent chats through OpenCode and ACPLink): architecture, state model, threading rules, settings, remote mode over SSH, permissions, strings, preview tool
- **[notebook-tools.md](docs/notebook-tools.md)** — The AI Assistant's notebook editing tools: the tools, snapshots and the gate, cell ids, evaluation, CellDiff, limits, tests
- **[staged-notebook-edits.md](docs/staged-notebook-edits.md)** — How the notebook tools edit where the front end makes no snapshots (15.0, the stock 16.0.0): proposals that the user reviews and applies, and how to remove this later
- **[cell-syntax.md](docs/cell-syntax.md)** — The syntax that shows cells to an LLM and reads them back: who calls it, guarantees and known gaps, cell tags and exact bodies, `cellsFromString`, what is refused, tests and the corpus measure
- **[agent-skills.md](docs/agent-skills.md)** — Adding a built-in agent skill: where it lives, who gets it (opt-in, personas, notebook skills, AgentTools), writing it for the Notebook Assistant and for evaluator-only apps, its costs, and testing it with real chats
- **[docs-todo.md](docs/docs-todo.md)** — Backlog of documentation still needed

## Special Considerations

The tools provided by the WolframLanguage MCP server are using Chatbook functions under the hood. For example:

- WolframLanguageContext uses `RelatedDocumentation` (`Source/Chatbook/PromptGenerators/RelatedDocumentation.wl`)
- WolframLanguageEvaluator uses `WolframLanguageToolEvaluate` (`Source/Chatbook/Sandbox.wl`)

Be aware that making changes to these functions or their dependencies and reloading the paclet in the WolframLanguageEvaluator tool may have unexpected effects on these tools.

As a fallback, you can write WL code in a temporary file and evaluate it with:
```bash
wolframscript -f "path/to/temporary.wl"
```

Or if it's very simple code:
```bash
wolframscript -code 'Print[1 + 1]'
```

Both of these will evaluate the code in an entirely separate process.

Note: To print input form from wolframscript, use `Print[ToString[expr, InputForm]]`.

You only need to use this wolframscript fallback if you're certain that your changes will affect the tools, or if the tools stop working as expected. The WolframLanguageEvaluator tool is designed to produce better output for AI than wolframscript.

Setting `$AllowInternet` persists in future sessions. Be sure to set back to `True` if you change it, or only modify it via `Block`.

The `BuildPaclet.wls` script temporarily disables the installed Chatbook paclet. Use `PacletEnable` to restore it if the script was interrupted. Be careful running this script while multiple agents are working on the repo.
