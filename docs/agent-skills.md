# Built-in Agent Skills

How to add an agent skill to Chatbook, and what we learned writing the first one, `resource-function-authoring` (Wolfram Function Repository definition notebooks). The `"Skills"` setting, the skill tool and the skill catalog are described in [tools.md](settings/setting-groups/tools.md#skills).

## Where a Skill Lives

- **Files:** `AgentTools/AgentSkills/<name>/SKILL.md`, plus files the skill refers to (usually `references/*.md`). The directory name must be the skill's `name`. `AgentTools/` is the default root of the `"AgentTools"` paclet extension. Don't put skills in `Assets/` or declare them as an asset too: the paclet build copies the files of each extension, and fails with `CopyFile::eexist` when two extensions have the same file.
- **Frontmatter:** keep it to `key: value` lines (and an indented `metadata:` map) without escapes, so that `simpleYAML` reads it. Anything else loads the YAML importer, which costs about 0.6 s on the first chat of a session. The `SimpleYAML-BuiltInSkills` test checks this.
- **Who gets it:**
  - Add the name to `$optInSkills` (`Skills.wl`) unless every chat should have it. A skill in the catalog costs tokens in every request: for the authoring skill, its catalog entry and the skill tool add about 2,000 characters (500 tokens) to the system prompt. Importing the skill adds about 30 ms to the first chat of a session; later chats reuse it.
  - Request it by name in the personas that should have it (`"Skills" -> {"name", ParentList}`), and add a test like `PersonaSkills-EvaluatorPersonas`. The persona's skill stays when the user's tool selection leaves out a tool the skill uses (for the authoring skill, the evaluator), so say in the skill what to do without it.
  - If it edits the user's notebook, add the name to `$notebookEditingSkills` (`Skills.wl`) too. Where notebook editing is a preview (15.0 and the stock 16.0.0), chats then only have it if the user turned notebook editing on. In the cloud, they never have it.
- **Other AI apps:** list the skill in the `"AgentTools"` extension of `PacletInfo.wl` (`"AgentSkills" -> {...}`), and check the extension with ``Wolfram`AgentTools`ValidateAgentToolsPacletExtension`` (AgentTools 2.2.37 or later).
- **A kind of resource definition notebook:** add its `"ResourceType"` to `$notebookTypeSkills` (`Skills.wl`). The skill's instructions are then added to chats about such a notebook without a tool call (see [Notebook Skills](settings/setting-groups/tools.md#notebook-skills)).

## Writing It

**Two kinds of readers.**

- In the Notebook Assistant, the model has the notebook tools (ReadCells, WriteCells, ...) and an evaluator that runs in the user's own kernel and front end.
- An app that gets the skill through AgentTools (for example Claude Code with the Wolfram MCP server) usually has only an evaluator in a separate kernel, and notebook tools that work on Markdown, if any.

Write SKILL.md for both. Say how to tell them apart, and put the evaluator-only procedure in its own reference file.

**Keep SKILL.md to what most tasks need,** and point to reference files for the rest, with a table saying when to read each. The model reads a reference with the skill tool's `path` parameter, and each file it reads is sent again with every later request of the turn. In the trial, a request to fill in a notebook read two references (55,000 characters) on top of SKILL.md (25,000), and chats with the skill sent 2 to 5 times as many input tokens as chats without it (most of them cached).

**Work out every recipe in a kernel before you write it down.**

- Read the source of the code the skill drives, and look at real examples of the result (for definition notebooks: approved submissions).
- Run each recipe in a kernel, with a hidden front end notebook where one is needed (`UsingFrontEnd`, `NotebookPut[..., Visible -> False]`).
- Keep a list of what wasn't verified, and check those points in the trial.
- Don't put in what came from private sources (internal repositories, server code); the skill ships in a public paclet.

**Say what the model must never do,** and guard it in every kernel you test in. The authoring skill never submits to the repository: the trial kernels had the submit functions and the submission requests replaced. Deployments for testing are private and are deleted afterwards.

**Know what the notebook tools can't do,** and give an evaluator recipe only for that:

- Evaluator writes are not shown to the user as changes to accept or reject. So the skill should use a notebook tool where there is one, and the model should say what it set with the evaluator.
- The tools refuse to change cells that aren't editable (in definition notebooks: the checkboxes). Cells that are only not deletable (the Title and the Description) are changed in place ([notebook-tools.md](notebook-tools.md)). With the evaluator, read the locked cell, unlock it with `SetOptions`, and write the changed copy over it, which is locked again. `NotebookWrite[cellObject, ...]` without the unlocking does nothing, or leaves the old cell next to the new one if the cell is only not deletable.
- The `options` of a cell tag are evaluated if the evaluator is the user's session, so a cell with a computed option doesn't need a call of the evaluator either (the label of the authoring skill's replies to reviewers).
- Cell syntax that is right for chat cells can be wrong for other styles:
  - ``` ``x`` ``` gives an `InlineCode` cell. Arguments in documentation are `StyleBox["x", "TI"]`, written as `<RawBoxes>StyleBox["x", "TI"]</RawBoxes>`.
  - A Markdown table gives chat boxes.
  - A new cell of a style that holds boxes needs a body of one `<RawBoxes>` piece. Add such styles to `$boxContentStyles` (`CellsFromString.wl`), as `UsageInputs` was. `TableNotes` has its own rule in `textContent`, since its cells can also hold a Markdown table.

**Tool output is formatted like a chat answer.** `ResourceFunction["Name"]` in a code block of a file that the model reads is drawn as a resource function box, which looks the resource up the first time each name appears in a session (0.4 s for a name that doesn't exist, about 1.8 s for the first one). Prefer names that exist, or few distinct names.

## Testing It

- **Unit tests** (`Skills.wlt`):
  - the frontmatter parses with `simpleYAML`
  - the personas request the skill
  - a notebook skill is added once, and only for its notebook type
- **Real chats** decide whether the skill works:
  - Run the Notebook Assistant window in a front end with a real model, on fixture notebooks, with and without the skill (a checkout without it).
  - One turn per scenario is enough to see most problems: give each the kind of request a user would make (fill in, create from session code, check and fix, answer reviewers, deploy, a general question about the notebook).
  - After each chat, check the result with code, not only by reading it: the checker's hints before and after, the forms of the cells, the files and cloud objects left behind, and the calls the guards refused.
  - Check the skill's cleanup recipes by looking in every store the code writes to, not only the one the recipe names. A Local deployment of a definition notebook also saves a `LocalObject` under `DeployedResources/`, which the first version of the cleanup recipe missed.
  - Read the transcripts too. They show which references the model read and why, where it ignored the skill, and messages from Chatbook (for example a `RegularExpression::maxrec` from `toolRequestParser`, which long tool results gave at the end of a turn).
