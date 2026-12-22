# ACP window: implementation notes

Notes for future work on the `feature/acp-integration` branch. They record what was learned while adding the MCP
server of the notebook tools (October 2026) that the code and [docs/acp-window.md](../docs/acp-window.md) don't say
or explain. Read docs/acp-window.md first: it is the reference for the design, threading rules R1-R8, settings, the
debug log and the tests. These notes cover the decisions behind it, measured behaviour of the kernel, front end and
OpenCode, and how to test and debug.

## Repositories

| Repository | Branch | What it has |
|---|---|---|
| Chatbook | `feature/acp-integration` | The ACP window (`Source/Chatbook/ACP/`) and its MCP server (`MCP.wl`), which now offers the Notebook Assistant's tools (the window's own notebook tools, `NotebookTools.wl`, were removed in December 2026) |
| AgentTools | `feature/local-socket-server` | `StartMCPSocketServer` / `MCPSocketServerObject` (`Kernel/Server/Socket.wl`, `HTTP.wl`), see its `docs/socket-server.md` |
| ACPLink | `feature/chatbook-fixes` | The ACP client used by the window. The MCP work only added tests: the mock agent's `mcp_request` step and a mock MCP server (`Tests/MockAgent/`, `Tests/ACP/MockMCP1.wlt`) |

* The work is in these commits:
  * Chatbook 367e1f61: the formatter fixes, see [Fixed bugs that also exist on main](#fixed-bugs-that-also-exist-on-main);
  * Chatbook 3a5f5f87: the MCP server and the notebook tools;
  * AgentTools f7de2ea: `StartMCPSocketServer`;
  * ACPLink f92afca: the mock agent's `mcp_request` step.

  The AgentTools branch has not been pushed yet.
* ACPLink's branch exists only locally: it is never pushed. The user gets it as `~/ACPLink.zip` (the repository
  with `.git`, without `__pycache__`), which is rebuilt after each ACPLink commit. Bugs found in ACPLink are fixed in
  ACPLink on that branch. Don't use or rely on its `research/chatbook-acp-ux` branch.
* Chatbook's tests run their own copy of ACPLink's mock agent (`Tests/Data/ACP/MockAgent/mock_acp_agent.py`, with its
  scenarios). It is identical to ACPLink's `Tests/MockAgent/mock_acp_agent.py`, so a change to the mock agent has to
  be made in both repositories.
* AgentTools has unrelated uncommitted changes under `.claude/skills/`. Leave them out of commits and don't revert them.
* Development checkouts are loaded with environment variables, which the code and the tests read:
  `ACPLINK_DIRECTORY` (the directory with ACPLink's `PacletInfo.wl`, e.g. `~/ACPLink/ACPLink`) and
  `AGENTTOOLS_DIRECTORY` (e.g. `~/AgentTools`). The ACP test files default to those locations when the variables are
  not set.
* **Release dependency.** Neither the installed AgentTools (2.2.0) nor the one that comes with Wolfram 15.0 has
  `StartMCPSocketServer`. Until an AgentTools release has it, ACP windows offer the agent no MCP server (no
  Chatbook tools) unless `AGENTTOOLS_DIRECTORY` is set. Chatbook checks the paclet's `PacletInfo.wl` `"Symbols"` for
  the function, so a release needs nothing else on Chatbook's side.

## Decisions

### The user's decisions

These are binding unless the user says otherwise:

* Tool calls run on the kernel's **main link**: the SocketListen handler only queues the call, `acpSchedule` wakes the
  pump, and the pump fires a hidden notebook's `Method -> "Queued"` button that drains the queue (the technique of
  `Developer/FrontEndServer`). The handler and the pump are preemptive evaluations, which must stay short.
* AgentTools got a **new exported function** (`StartMCPSocketServer`), not an option of `StartMCPServer`. Its
  `"EvaluationFunction"` option is how the caller chooses where calls are evaluated.
* **Tools:** the server offers the tools of a Notebook Assistant chat (main's notebook tools, `create_notebook`, the
  evaluator in the user's kernel session, documentation, ...), not tools of its own (December 2026; until then the
  window had six notebook tools of its own and none that evaluated code), except `web_fetcher` (OpenCode has its own
  webfetch tool). The evaluator (`$acpMCPAskTools`: `wolfram_language_evaluator`) needs the user's approval through
  OpenCode's `"ask"` permission rule. The notebook edit tools (`edit_in_cell`, `write_cells`) don't ask: the user
  accepts or rejects their edits afterwards, as in a Notebook Assistant chat. Known and accepted: code that their
  `evaluate` runs runs without asking, before the user accepts the edit.
* **The user's settings for notebook edits count for agents as for the Notebook Assistant** (2026-12-22, to be revisited
  if necessary): `"AutoApplyNotebookEdits"` applies an agent's edits without asking when its turn ends, but not after
  Stop, and `"NotebookEditing"` counts both ways, so it also turns on the preview in 15.0 and the stock 16.0.0.
* **The server is named `WolframFrontend`**, not `Wolfram`: OpenCode would replace the user's own Wolfram MCP servers
  (AgentTools adds them under `Wolfram`) with a session server of that name. The agent of a local window that gets the
  server keeps the user's Wolfram MCP servers, except for their tools that conflict with the server's
  (`$conflictingWolframMCPTools`: WolframLanguageEvaluator, ReadNotebook, WriteNotebook), which the inline config
  denies (`conflictingToolPermissions`). Their other tools (TestReport, CodeInspector, SymbolDefinition, the paclet
  tools, ...) can take long, and run in the servers' own kernel. Until December 2026 the server was named `Wolfram`
  and the user's Wolfram MCP servers were turned off for the agent.
* **Images** in the agent's text whose URL is an expression URI of this kernel (`attachment://`, `expression://`,
  `audio://`, `video://`, `dynamic://`) show the expression from `$attachments`, as in a Notebook Assistant chat.
* **Expression URIs in the agent's code** (`<!attachment://...!>`, which the evaluator's hints ask for) show their
  expressions, as in the Notebook Assistant, and the evaluator has the Notebook Assistant's options (session mode, the
  expression URI prompt). The rest of the code is shown as written.
* **Thoughts** in the window look as in main's chats (main's thoughts templates), not as the window's own design.
* **The "Working" and "Worked for" openers** look as main's work group folds (December 2026). The live header has
  their look (the chevron before the label, gray, "Working ▪ 12s ▪ <icon> <activity>", a "Hide" line) with the
  kernel's open state. The final cell uses main's work group cell and its "Worked for 12s" header, also for stopped
  and failed turns (the reason stays in the status line or error box below) and for turns of only thoughts. The time
  spent waiting for approval stays a tooltip on the header. Main's stylesheet is unchanged.
* **Text separates the work groups** (December 2026), as in main's chats: the agent's messages between tool calls are
  shown, in the live view as they are written and in the final cell, and each run of work between them is its own
  group, with its own time (from the end of the message before it to the start of the message after it, without its
  waits for approval). Only the last group of a running turn has the "Working" header; there is none while the agent
  writes. Until then, one "Working"/"Worked for" opener held the whole turn before the answer, messages included, and
  the live view showed nothing until it was opened. The final cell's markdown (`"CellToStringData"`) has the messages
  between the groups too.
* **The agent's logo** (December 2026) shows that an external agent answers, not a Wolfram assistant: it replaces
  Chatbook's assistant icon on the agent's messages, and is at the right end of the toolbar's folder row (under the
  menus) rather than in the input field, with the agent's name and version before it (they were the status row's).
  OpenCode's logo only (a static template) for this prototype; later it should follow the window's agent.
* **Related documentation** (December 2026): a message gets the Notebook Assistant's documentation catalog
  (`RelatedDocumentation[..., "CatalogPrompt", 50]`) as a second text block for the model only (`audience`
  `["assistant"]`, in `<system-update>` tags), not as tags in the user's text. Only local windows whose sessions get
  the MCP server with `documentation_lookup` get it (remote windows get nothing for now). The search is warmed up once
  per kernel when a window connects (a main link job), and messages sent before that has finished go without a
  catalog, rather than waiting for it. See docs/acp-window.md, "Documentation context".
* **The window's instructions for the model** (December 2026): the parts of the Notebook Assistant's base prompt that
  the window's formatting relies on (`wl` code blocks, `paclet:` documentation links with plain labels instead of web
  URLs, `$$` math, tool result image links) and its Wolfram Language style (for new code only) are a file in the
  paclet (`Assets/ACPInstructions.md`) that a local OpenCode gets in its config's `"instructions"`, so OpenCode puts it
  in the system prompt; remote windows don't get it (the file isn't on that computer). A catalog that lists a Function
  Repository function also gets the base prompt's Function Repository instructions in its block. OpenCode's Claude Code
  compatibility (`CLAUDE.md` files and `.claude` skills, the user's and the project's) is left on, as in a terminal:
  `OPENCODE_DISABLE_CLAUDE_CODE` would also drop a project's own `CLAUDE.md`. The formatter's broken links with code
  in their label were a main bug (#2096), fixed there by #2144. See docs/acp-window.md, "OpenCode configuration".
* **Remote (SSH) windows** get no MCP server (`mcpServers -> {}`): their agent can't reach this computer's 127.0.0.1.
* Real OpenCode sessions in the test project folder (`~/TestProject`) may be used for testing, as long as usage isn't
  extreme.
* The formatter fixes are a commit of their own, to be split into a PR against `main` (see
  [Fixed bugs that also exist on main](#fixed-bugs-that-also-exist-on-main)).

### Design choices made during the work

These can be revisited:

* No approval check on Chatbook's side, and the permission panel's options are unchanged. Approval rests on OpenCode's
  rules (`OPENCODE_CONFIG_CONTENT`).
* `"ACPMCPServer" -> Automatic` offers the server only when Chatbook starts the agent's own program. A command line
  that runs a wrapper (docker, env, ssh, ...) may not pass `OPENCODE_CONFIG_CONTENT` on, so its agent could call the
  evaluator without asking; it gets the server only with `True`.
* **An AgentTools that is already loaded is never reloaded**, with one exception: if it has no `StartMCPSocketServer`
  (it is too old, e.g. the installed 2.2.0 that the front end preloads), and `AGENTTOOLS_DIRECTORY` names an AgentTools
  that has the function and is the one `Needs` would load, that one is loaded with `Get` instead. An AgentTools that
  already has the function is kept for the kernel session, even when the checkout is newer or was edited. Restart
  the kernel to pick up AgentTools edits.
* **The queue is a list of messages in click order** (`"QueuedPrompt"`, UI.wl's `acpQueuePrompt`), each with the time
  of its Send click, rather than one merged message: a message whose attachments were prepared first goes where its
  click was, and the messages are merged into a turn only when it is sent (`queuedBatch`), as far as they stay within
  the caps of one message; the rest are the next turns. Giving an over-cap message back instead was the alternative;
  the user's decision that a prompt notebook's Send "queues exactly like the input field" favoured sending it later.
* **The logo's size and look** follow OpenCode's brand guide (https://opencode.ai/brand): its smallest size,
  16 × 20 points (about 13.6 × 17 at the window's magnification 0.85), its light and dark colors. Two points that
  don't quite follow it: the clear space on messages is less than two strokes, and the guide says not to put other
  words next to the logo, while the toolbar has the agent's name and version before it (small, muted, 8 points of
  clear space). A remote window's version text doesn't name the host, which the folder label shows.
* **A session restored from the same folder gives the pending messages back**, as one of another folder, New and a
  folder change do (`acpReturnPendingMessages`), rather than disabling Restore while a message is being prepared.

## Measured behaviour (Wolfram 15.0 front end, 15.0.1 kernel)

Measured with experiments; the design depends on them.

* **Preemptive evaluations.** SocketListen handlers and ScheduledTask bodies (the pump) are preemptive: a 5 s job in
  either gave 0 `Dynamic` updates. A queued button's evaluation runs on the main link, and Dynamics keep updating.
  The front end merges the triggers of a button while a run is pending, and drops the pending run when the evaluation
  ahead of it is aborted, so a watchdog must fire it again.
* **Scheduler deadlock.** Bursts of one-shot ScheduledTasks (also `SessionSubmit`) can hang the kernel for good. Use
  one recurring task that drains a queue (`acpSchedule`); ACPLink's `Integration1.wlt` checks its sources for this.
* **SocketListen leaks file descriptors.** About 4 for each connection the client closes and about 2 for each one the
  server refuses. They are never given back, not even by `DeleteObject` of the listener. Starting and stopping a server
  without connections leaks nothing. Counting `/proc/self/fd` costs about 0.13 ms.
* **What happens past 1024 file descriptors** (select()'s limit) is uncertain. It was observed once, on 2026-10-10:
  the front end server's listener in a front end's kernel stopped answering above 1024, and a wolframscript kernel
  segfaulted at 1064. In this work, a wolframscript kernel still answered at 1953. So the server stops when idle, and
  the file descriptor guard (`MCP.wl`) stops it at 768, 75% of 1024, as a precaution.
* **Stalls.** After the main evaluation ran inside `PreemptProtect`, an overdue recurring ScheduledTask runs before the
  SocketListen data events that queued up meanwhile. AgentTools' maintenance pass therefore notices a stall when it
  runs more than two intervals (10 s) late. The 30 s timeout of a partial request then counts from the end of the
  stall, so the client gets no 408 for it. Shorter stalls still count against the client.
* Inside a ScheduledTask, `Stack[_]` also holds the frames of the main evaluation it interrupted. Code that inspects
  the stack from the pump or a handler (such as internal-failure reporting) must not walk it: it may hold large user
  data.
* **Front-end evaluable functions.** In a headless front end, with the functions blocked in the kernel,
  `` MathLink`CallFrontEnd[FrontEnd`Value[FEPrivate`If[TrueQ[x], ...]]] `` is evaluated by the front end: `TrueQ` is
  front-end evaluable (as `CurrentValue`, `FEPrivate`If`, `FEPrivate`SameQ`, `FEPrivate`MatchQ`), `StringQ` is not
  (the If came back unevaluated). `CurrentValue` of a closed notebook is `$Failed` there. The prompt notebook's docked
  cell relies on both.
* `CheckAbort` does not see `TimeConstrained`'s abort; `WithCleanup` does. Use `WithCleanup` for cleanup that must
  also run on a time-out.
* **What the kernel sees.** In a real front end's kernel, `$Notebooks` is `True` and `$ParentLink` is a `LinkObject`.
  Under `UsingFrontEnd` (the tests, CI), the main evaluation has `$Notebooks` and a front end but no parent link, and
  the pump's tasks see `$FrontEnd === Null` and `$Notebooks` `False`. `notebookFrontEndQ` relies on this, and it was
  confirmed in a real front end (`"MCPToolCall"` logs `"Mode" -> "MainLink"`).
* **The front end preloads AgentTools.** The front end's kernel loads the installed AgentTools at startup, because the
  AI Settings preferences use it (`MiscExpressions.tr` references `` Wolfram`AgentTools`DetectedMCPClients ``). So a
  `PacletDirectoryLoad` of a checkout is not enough in a front end; `AGENTTOOLS_DIRECTORY` (or Reconnect after setting
  it) is.
* **Linear syntax runs code.** The private-use characters U+F7C0 to U+F7CD in a string are the front end's linear
  syntax (`\!\(...\)` as the kernel reads it inside a string literal). The front end turns such strings into boxes
  when they are box data, and the box constructor (U+F7C8, `\*`) makes it evaluate any box expression in the kernel.
  Box data is what MakeBoxes, ToBoxes, `clickToCopy`, a string in `Cell[BoxData[...]]` and code cells produce. Strings
  in `TextData` and plain string cells are shown as text. Typed ASCII backslashes are inert. `ToExpression[boxes, StandardForm, HoldComplete]` of a `TemplateBox` with an `InterpretationFunction` runs
  that function: `HoldComplete` does not protect box parsing. Nor does it for text: `ToExpression[text, InputForm,
  HoldComplete]` of a notebook file with `\!\(\*TemplateBox[..., InterpretationFunction -> f]\)` outside its strings
  runs `f` (verified in 15.0.1), so an attached `.nb` file is only parsed without linear syntax outside its strings and
  comments (Attachments.wl).
* **Reading notebooks evaluates them.** Releasing a parsed notebook file from `HoldComplete` evaluates its cells:
  `Notebook[{Cell[BoxData[RowBox[{"a", CreateFile[f]}]], "Input"]}]` creates `f` (also for the plain text that `Put`
  writes). `NotebookRead` and `NotebookGet` of an open notebook (here: opened from such a file) do the same: the kernel
  evaluates the cells the front end returns (verified 15.0.1, headless). `` FrontEnd`ExportPacket[nbo, "NotebookString"] ``
  returns the notebook as the text of a file without that. CellToString evaluates code in strings and boxes too: a
  string box with `"\!" <> ...` (typed backslash) or with linear syntax, a `ChatbookWLTemplate`'s input, a video's or
  audio's interpretation, `DynamicBox[ToBoxes[If[$OperatingSystem === ..., code, ...]]]` and a `RawData` cell all ran
  `CreateFile` (Serialization.wl). So Attachments.wl reads notebooks as text, makes every symbol that is not inert
  `inertSymbol[name]` before anything is evaluated, and defuses those strings and boxes ("Reading Notebooks",
  `acpDefusedCells`).
* **Graphics boxes hold their arguments.** `GraphicsBox`, `RasterBox` and other boxes are `HoldAll`: a `:>` replacement
  in them is inserted unevaluated (`decompressedData[...]` stayed in a `LineBox`, and the front end drew an error), so
  replacements in boxes use `RuleCondition`; a `Sequence[]` in their options stays (use `DeleteCases`). A 15.0 plot is
  `GraphicsBox[{InterpretationBox[{TagBox[primitives, Annotation...], StyleBox[DynamicBox[(Charting`HighlightActionBox
  ...&)[...]]]}, ...]}, {options}]` with options as a list; a bar of a `BarChart` is
  `DynamicBox[{FEPrivate`If[CurrentValue["MouseOver"], ...], RectangleBox[...]}]`. `Uncompress[s, h]` with a
  `HoldAllComplete` head holds the data, and `MemoryConstrained` stops it (116 KB of compressed text made 240 MB).
* **Front-end-only Dynamics across notebooks.** A Dynamic that only uses `CurrentValue`, `` FrontEnd`EvaluationNotebook ``,
  `TrueQ` and `` FEPrivate` `` functions is evaluated by the front end alone (also in a headless front end, without the
  kernel), and it can read another notebook's TaggingRules through a `NotebookObject` stored in its own:
  `CurrentValue[CurrentValue[EvaluationNotebook[], {TaggingRules, "ACPPrompt", "Owner"}], {TaggingRules, "ACP", "Busy"}]`.
  For a closed notebook that gives `$Failed`, which a `PaneSelector` key `$Failed` does not match;
  `` FEPrivate`MatchQ[x, _String] `` works (verified headless, 15.0). A symbol in it, such as a variable, is held
  and gives `$Failed` (the front end can't evaluate it). The prompt notebook's docked cell relies on this
  (PromptNotebook.wl).
* Aborting the main link from outside: a preemptive `FrontEndTokenExecute["EvaluatorAbort"]` aborted the wrong
  evaluation; a real Alt+. keystroke (`fe.py key alt+period`) works.
* **The attached input cell is laid out again on every keystroke** (its InputField writes the TaggingRules
  continuously) and on every update of the window's views: with a 400-row diff grid in the permission panel, typing
  took 0.3 to 0.55 s per keystroke in a real front end (Linux, Xvfb). A scroll pane with `UpTo[260]` limits only what
  is shown, not what is laid out. Grid rows cost about a millisecond each to lay out (`Rasterize` with
  `"BoundingBox"`); a plain string of 2,000 lines about 0.1 s in all. Hence the panel's bounded preview and the
  details window's text cells (see docs/acp-window.md, "Large requests").
* **Line diffs:** `SequenceAlignment` on line lists is quadratic in the lines (10,000 lines: about 1 s) and not always
  minimal (68 of 2,000 random small cases). `LongestCommonSequencePositions` is exact and takes time in proportion to
  the pairs of equal lines (5,000 lines with 100 changes: 4 ms; 10,000 equal lines: 6.5 s), hence the budget and the
  anchors of `acpLineDiff`. `LongestOrderedSequence` of 50,000 numbers takes 6 ms.
* Assigning a span of a list that is not packed (`keep[[a ;; b]] = True` on `ConstantArray[False, n]`) copies the
  list: `collapseContext` was quadratic that way (40,000 rows: 1 s). A packed 0/1 mask (`ListCorrelate`) takes
  milliseconds.
* **bash** (5.x, checked with `bash -c`): `let x=1<<4` starts a here document (the `<<` is read before `let` sees it);
  a `#` right after `>` starts a comment; `<<"E"OF` has the word `EOF`; a here document without its word line runs to
  the end of the command. `shellSplitCommands` takes none of these as a comment or a here document, so their words are
  read as commands: more "Always allow" patterns, never fewer.

## OpenCode 2.0.26

* It advertises `agentCapabilities.mcpCapabilities.http` and takes ACP MCP servers as
  `{"type": "http", "name", "url", "headers": [{"name", "value"}]}` in `session/new`, `session/load` and
  `session/resume`.
* It registers an ACP session's MCP servers per project folder, by name. With a config server of the same name, OpenCode
  2.5 starts that one at launch and again for the session, then replaces the session's copy with the ACP one. So the
  window's server is named `WolframFrontend`, not `Wolfram`, the name of the user's own Wolfram MCP servers, which the
  agent keeps.
* **Denied tools** (verified with OpenCode 2.5 and a fake OpenAI-compatible model server that logs the requests): a
  `"deny"` permission rule for an MCP tool, by its exact name or by a wildcard such as `"*_WolframLanguageEvaluator"`,
  leaves the tool out of the tools that the model gets (the Code Mode catalog had "Wolfram (7 tools)", then
  "(4 tools)"). The wildcard matches the tool under any server name; the window's server's lower case tools
  (`wolfram_language_evaluator`) are not matched. Chatbook denies the conflicting tools this way
  (`conflictingToolPermissions`).
* **Inline config and MCP servers** (verified with OpenCode 2.5; Chatbook turned the user's Wolfram MCP servers off
  this way before it denied only their conflicting tools): an inline (`OPENCODE_CONFIG_CONTENT`) entry with only
  `{"enabled": false}` is ignored; a whole entry, `{"type": "local", "command": [...], "enabled": false}`, turns the
  server off. An entry in the project folder's `opencode.json` takes precedence over the inline config. An ACP
  `session/new` server named `Wolfram` still starts when the inline config turns `Wolfram` off.
* It appends `?codemode=false` to the URL, sends no `Origin`, keeps connections alive, and gets 405 for `GET` (fine).
  Its HTTP client (Bun) drops a request that gets no bytes for about 5-6 minutes, so a pending call's event stream
  needs keep-alive comments (AgentTools sends one every 15 s).
* **Code Mode** (the default): the model calls the tools from JavaScript in OpenCode's `execute` tool, e.g.
  `return await tools.WolframFrontend.write_cells({notebook: "c6d32676", cells: "..."});`. The script runs in a
  restricted interpreter (acorn-based) where the `tools` identifier is the only way to reach a tool: no `eval`,
  `Function` constructor, `globalThis`, getters or `with`.
* **Permissions.** OpenCode checks the permission `<server>_<tool>` (e.g. `WolframFrontend_wolfram_language_evaluator`)
  before it calls an MCP tool, and allows MCP tools by default. A Code Mode permission request names neither the tool
  nor its input: its `toolCall` is `{name: "execute", rawInput: {code}}`, checked in OpenCode's bundled code. That is
  why the permission panel parses the script (`acpExecuteScript` in `Transcript.wl`). The parse is best effort, and the
  panel always shows the script itself.
* "Always allow" is saved in OpenCode's database (`~/.local/share/opencode/opencode.db`), and saved rules take
  precedence over the config's `"ask"` rules (the last matching rule wins). Never modify that database. To test
  approval prompts, use a project folder without saved grants for the tool, and click "Allow once" only.
* Pass permission rules through `OPENCODE_CONFIG_CONTENT`, never `OPENCODE_CONFIG_DIR`.
* An OpenCode process connected to the user's Wolfram MCP server uses about 1.5 GB of memory.

## Security model

* **Tokens.** Each connection gets its own bearer token (256 random bits). It is a secret: it never reaches a message,
  a log entry, the queue, the TaggingRules, a persisted setting, the disk, or a `Failure`'s `"Evaluation"` or
  `"Arguments"`. The in-memory `"Stack"` of a Chatbook internal failure (a delayed value, e.g. of a failure kept in
  `$acpDebugLog`) can hold it, so never print an expanded `"Stack"`. Tests compare tokens but never print them. Don't
  write a token to a file or to output while debugging, not even to a scratch file.
* **Untrusted text.** Everything the agent, a tool result or a web page says is untrusted. The ACP window formats it
  under `withUntrustedContent`: no image imports (an image whose URL is an expression URI of this kernel,
  `attachment://`, `expression://`, `audio://`, `video://` or `dynamic://`, shows the expression that `$attachments`
  holds, or the "image not found" placeholder), no special forms that evaluate or look things up online, no entity decoding. `neutralizeLinearSyntax` replaces linear-syntax characters with U+FFFD in text, code, the characters that
  formatting creates (HTML entities, TeX `\char`) and tool-call views. Both are defined in `Formatting.wl`.
  `withUntrustedContent` alone does not stop linear syntax.
* **Known gaps that were left alone** (out of scope; each has a `FIXME` comment):
  * `sandboxFormatter` (`Sandbox.wl`): sandbox results are shown live, so their dynamic content (or linear syntax in
    their strings) runs code in the user's kernel when shown.
  * `makeToolCallOutputSection` (`Formatting.wl`): tool formatters other than `toolAutoFormatter` get results that are
    not neutralized.
  * `insertSelectionMarkers0` (`ChatModes/Context.wl`): the left selection marker is dropped before an inline cell
    with no string right before it.
* **AgentTools' internal failures** redact secrets before anything reaches a message, a bug report or a log file:
  the values of secret keys, `Authorization` header lines, `Bearer` tokens, and every occurrence of secrets registered
  with `` Wolfram`AgentTools`Common`withFailureSecrets `` (the socket server registers its tokens and each request's
  token). The evaluation stack is not searched (it may hold the user's data, see above). The `InternalFailures` log
  directory is made private (0700).
* **File descriptors.** The guard (a count every 5 s, Linux only) catches slow growth, such as many OpenCode
  reconnects, but not a deliberate local flood of connections. What limits an attack is that the server listens only
  while a window uses it, and for 30 s after that.

## Testing

* Use the TestReport tool, or `wolframscript` runners in a scratch directory. Never run a kernel with a repository
  root as its working directory: a run there once left a stray `Resources/` cache in Chatbook.
* Run one kernel at a time with a lock, e.g. `flock -w 3600 <scratch>/kernel.lock wolframscript -f run.wl`, when
  several agents test at once.
* **CI-like run.** CI runs every test file in one kernel, under `UsingFrontEnd`, in the context `` PacletCICDTest` ``,
  in `FileNames` order. A file passing on its own is not enough. Before relying on CI, run all `Tests/ACP*.wlt` that
  way, then the whole suite (`CurrentChatSettings.wlt` first).
* Results at the end of this work:
  * the 13 ACP files and `Formatting.wlt` in one kernel, CI-like, under `UsingFrontEnd` (2026-10-22, after the
    finalization freeze, the front-end-only "Worked for" opener and the cut of titles without an object): 1277/1277, of which the ACP files 1210;
  * earlier, the whole Chatbook suite: 1645/1646, the failure being the flake below (the last CI-like build, 2026-10-22:
    1,848 tests in 28 files, no failures);
  * AgentTools: 3543/3543, each file in its own kernel.
* **Known flaky or pre-existing failures:**
  * CodeCheck `11_03_brackets` hits its 1 s limit on a loaded machine. It also fails on HEAD.
  * The headless front end of `UsingFrontEnd` sometimes segfaults at kernel shutdown, after the results (exit code 0).
  * ACPConnection `Session-New` timing, rarely.
  * `ACPMCP-Queue-DrainAbortReleases` is probabilistic (300 seeded random aborts).
  * `Formatting.wlt` `Markdown-External-Slash-ToolCall` fails only after the Reasoning and Skills tests in the same
    kernel.
  * `ACPRendering-LiveView-Frozen`, and rarely `ACPRendering-ToolCard-DeclinedStoppedNoOutput`, fail only after
    `ACPFolderPicker.wlt` in the same kernel. For the second, the pump that it leaves running drops the test's made-up
    turn (2-3% of its runs in a loop, 2026-12-22).
* The MCP server and mock-agent tests need AgentTools with `StartMCPSocketServer`, ACPLink and python3. CI has none of
  them, so those tests give `Missing["TestSkipped"]` there: run them locally.
* Each fix of this work was checked with a mutation run: the fix is reverted and the new test must fail. Keep doing
  that for security-relevant tests.
* The MX file was not built during this work (`Scripts/BuildMX.wls` disables the installed Chatbook paclet). MX safety
  rests on the code:
  * no literal AgentTools symbols (`agentTools["name"]`);
  * the pump button's `ButtonFunction` is the fully qualified `` Wolfram`Chatbook`ACP`Common`acpMCPDrain ``;
  * state symbols are initialized under `If` guards.

  Build and test the MX before a release.
* Don't write test IDs' `@@` suffixes: the pre-commit hook (`Scripts/.githooks`, `Scripts/FormatFiles.wls`, in
  Chatbook and AgentTools) adds them. The hook rewrites every staged `.wlt` file and stages it whole, so re-run those
  tests after a commit.

### End-to-end check in a real front end

Use the drive-frontend skill (`Developer/FrontEndServer/fe.py`). Run one front end at a time, and stop it afterwards.
`fe.py` opens a new socket connection for every request and ping, and each one leaks file descriptors in the front
end's kernel. A long `fe.py` session (e.g. a long `fe.py wait`) can therefore trip the MCP server's file descriptor
guard, which turns the MCP server off for the kernel session (`"MCPServerFdLimit"`). Keep waits short, check
`ls /proc/<kernel pid>/fd | wc -l`, and restart the front end well before 768. `~/TestProject` has saved "always"
grants for edits and some shell commands; for approval tests it must have none for the server's evaluator
(`WolframFrontend_wolfram_language_evaluator`, the only tool of the server that asks).

1. `fe.py launch --chatbook`, then in its kernel:

   ```wl
   SetEnvironment["ACPLINK_DIRECTORY" -> ".../ACPLink/ACPLink"];
   SetEnvironment["AGENTTOOLS_DIRECTORY" -> ".../AgentTools"]
   ```

2. Open a notebook to work on (e.g. one titled `OrbitNotes`), then
   `ShowNotebookAssistance[None, "ACPWindow", "ChatNotebookSettings" -> <|"ProjectDirectory" -> dir|>]`.
3. The debug log (`` Internal`BagPart[Wolfram`Chatbook`ACP`Common`$acpDebugLog, All] ``) should show
   `"MCPAgentToolsReloaded"` (version of the checkout) and `"MCPServerStarted"`.
4. Send a prompt with `ShowNotebookAssistance[None, "ACPWindow", "Input" -> "...", "EvaluateInput" -> True]`, for
   example asking it to append a paragraph to `OrbitNotes` with write_cells, then to evaluate `Prime[10]` with the
   evaluator.
5. write_cells does not ask. For the evaluator, the permission panel shows the tool, its code, and the script. Take a
   screenshot and click "Allow once" (`fe.py click --image U,V`).
6. Expect `"MCPToolCall"` with `"Mode" -> "MainLink"` for both calls, and the new cell in the notebook, with its edit
   shown as in a Notebook Assistant chat.
7. Close the window. About 30 s later, expect `"MCPServerStopped"` (`"Reason" -> "Idle"`) and no `opencode` process.

This passed near the end of the work, before the last review round's smaller fixes to the script parser and the
formatter. An earlier run also checked a call waiting behind the user's `Pause[40]` and recovery with Alt+. Abort and
wait behaviour can only be checked in a real front end. Those runs used the window's own notebook tools
(InsertCells). With the Notebook Assistant's tools, steps 4 to 6 were run on 2026-12-09 in a source-built 16.0 front
end with OpenCode 2.5 (GPT-6.2 Sol and Sonnet 5.5): list_notebooks, read_cells (also "selection"), get_outline,
search_notebook, write_cells (insert, replace, evaluate), edit_in_cell, open_notebook, the evaluator, web_fetcher and a
rejected edit; the edits were shown as diffs in the notebook. That run had the server as it was then: named
`WolframNotebooks`, with `web_fetcher`, and with permission requests for the edit tools. The idle stop and the abort
were not rerun. The notebook
tools need a front end that makes snapshots, or the preview of notebook editing that the user turns on in 15.0 and the
stock 16.0.0 (docs/staged-notebook-edits.md); otherwise the server offers notebook_reader instead. The preview was run
on 2026-12-22 in a 15.0 front end with the mock agent (Tests/Data/ACP/MockAgent, `mcp_request` steps), not yet with a
real one: a turn's edits offered at its end, a second turn that goes on from them, Apply, edits applied without asking
(`"AutoApplyNotebookEdits"`) and their Undo, Stop, and another chat that edits the notebook during the turn.

## Open issues and ideas

* Release AgentTools with `StartMCPSocketServer` (see [Repositories](#repositories)).
* **The permission panel's summary of a script** is best effort against agent-written JavaScript. Each review round
  found new shapes that hid a call: decoys in comments, regex literals or templates; aliases; unusual whitespace. The
  current rule adds "and other tools" whenever the parse is unsure. A real fix needs OpenCode to put the tool's name
  and input in its permission requests; that is worth raising upstream.
* `acpPermissionNotebooks` parses the script in ACPLink's reader handler. Parsing is linear and bounded (at most about
  0.4 s for a 100 KB adversarial script), but it could move to the pump.
* The 15.0.1 SocketListen file descriptor leak should be reported against the kernel.
* An abort in the last few evaluation steps of `StartMCPSocketServer`'s return can still leave a server running.
  This is documented in AgentTools.
* Remote windows would need ssh reverse forwarding to offer the server.
* The agent doesn't get Chatbook's skills (`activate_skill` is left out). An MCP extension offers skills over MCP: once
  AgentTools supports it, the server can offer them that way.
* Switching `"ACPMCPServer"` between `Automatic` and `True` reconnects a local window even when what is offered stays
  the same.
* The localized `.tr` files hold English text for the ACP strings.

## Fixed bugs that also exist on main

Found while making the window's formatting safe, and fixed in commit 367e1f61. It changes `Formatting.wl` and
`Tests/Formatting.wlt`. It also declares `neutralizeLinearSyntax` and `withUntrustedContent` in `CommonSymbols.wl`,
which the tests need, and adds the `sandboxFormatter` FIXME in `Sandbox.wl`. For a PR against `main`, cherry-pick the
whole commit. It applies cleanly to `main`, and `Formatting.wlt` passes there (63/63). The fixes:

* A `DateObject` with non-literal options (e.g. `TimeZone -> (code; 0)`) or an entity with a non-literal qualifier in
  a model's reply or a tool result ran that code when the chat formatted it. Such expressions now stay plain code.
* Linear-syntax characters in a reply, a tool result (e.g. a fetched web page), a tool call's parameters, or created
  from `&#xF7C1;` or TeX `\char` ran kernel code when shown. They now show as U+FFFD (also in `StringToBoxes`). A model
  that repeats genuine linear-syntax output now shows the box text instead of the formatted expression.
* HTML entity decoding lowercased anything shaped like `&...;` and decoded inside code, corrupting code such as
  `Map[#^2 &, M];` and `"&amp;" -> "&"`. Now only real entities are decoded, and only outside code.
