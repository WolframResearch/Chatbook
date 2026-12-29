(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`NotebookTools`" ];

HoldComplete[
    `$notebookToolSpecs,
    `notebookEditingPreviewQ,
    `notebookEditingQ,
    `notebookToolsSupportedQ
];

Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* The notebook editing tools of the AI Assistant (window and sidebar), which docs/notebook-tools.md describes.
   $notebookToolSpecs gives their specifications, which Tools/DefaultToolDefinitions/NotebookTools.wl registers as
   default tools. This file has its own context for its helpers. A name that CommonSymbols.wl declares is the shared
   symbol here too (cellStyles, chatExcludedQ), so no helper has such a name: beginDefinition would clear the shared
   function.

   * The model never edits the user's notebooks directly. The tools read an open notebook as it is. For an edit the
     front end makes a hidden snapshot of it, which the tools then read and write. Right after the tool call, the
     edits are shown in the user's notebook as changes that the user accepts or rejects (showToolCallEdits, CellDiff),
     and the snapshot is closed; the next edit starts from the notebook with those changes. A snapshot of a file or a
     new notebook is shown when the chat's turn ends (showChatEdits).
   * Where the front end makes no snapshots (15.0, the stock 16.0.0), the edits go another way: StagedNotebookEdits.wl
     has definitions for some of the functions here that then come first ($stagedEdits). There notebook editing is a
     preview, which the user turns on (notebookEditingQ).
   * Cells are text in the cell syntax of docs/cell-syntax.md, which the kernel reads and writes: CellToString with
     "IncludeXML" and "PreserveBoxes", and cellsFromString. The front end only gives and takes cell expressions.
   * What is done with a notebook goes through notebookFrontEnd. Which notebooks there are comes from listedNotebooks,
     userNotebook and excludedFileQ. Tests replace the first three with a made-up front end.
   * A cell has one id in a chat, in the notebook context and in the tools (withNotebookCellSyntax).
   * A tool's function takes the arguments as an Association and gives a String, or <| "Result" -> Failure[
     "NotebookToolError", ... ], "String" -> an error text for the model |>. For an internal failure the model only
     learns that the tool failed. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$idLength         = 8;     (* characters of a notebook id *)
$minPrefixLength  = 6;     (* the shortest start of a notebook id that is accepted *)
$previewLength    = 80;    (* characters of a cell in an outline *)
$outlineLimit     = 300;   (* cells in one outline by default *)
$maxOutlineLimit  = 2000;  (* at most *)
$readBudget       = 40000; (* characters of cells in one result (at least one cell is shown) *)
$cellLength       = 10000; (* characters of the body of one cell in a result, unless the whole cell is asked for *)
$searchLimit      = 50;    (* matches that SearchNotebook shows by default *)
$maxSearchLimit   = 500;   (* at most *)
$searchTimeLimit  = 10;    (* seconds that one search may take *)
$snippetLength    = 160;   (* characters of the line of a match that SearchNotebook shows *)
$maxQuotedLength  = 80;    (* characters of an argument that an error message repeats *)
$maxPlaces        = 12;    (* places of a text in a cell that an error message lists *)
$maxSnapshots     = 10;    (* snapshots open at a time (they are hidden notebooks in the front end) *)
$maxCellTables    = 20;    (* tables of cell ids that are kept: one for each chat and notebook *)

(* Whether the names of files are compared without regard to letter case, as the file systems of Windows and macOS
   compare them. Not a value of its own: the MX is built on another system. *)
$ignoreFileCase := $OperatingSystem =!= "Unix";

(* The function of CellDiff's notebook comparison (Assets/CellDiff/CellDiffNotebookDiff.wl, see notebookDiffFunction),
   the cell tag that it gives every cell that shows a change, the tags of a cell that only shows a deletion or an
   insertion, and the tag of its toolbar *)
$notebookDiffFunction = "CellDiffNotebookDiff`ShowNotebookDiff";
$diffTag              = "NotebookDiff";
$deletedTag           = "NotebookDiffDeleted";
$insertedTag          = "NotebookDiffInserted";
$toolbarTag           = "NotebookDiffToolbar";

$toolErrorTag = "Wolfram`Chatbook`Tools`NotebookTools`ToolError";
$writeTag     = "Wolfram`Chatbook`Tools`NotebookTools`Write";

(* The attributes of a cell tag that are WriteCells' own: cellsFromString gives them back as it finds them *)
$writeAttributes = { "after", "before", "delete" };

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*State*)

(* Not reset if this file is loaded again. In the MX build they start out empty.
     $snapshots      handle -> the record of a snapshot (notebookRecord); at most $maxSnapshots
     $snapshotCount  the number of the last handle s1, s2, ... (a snapshot of an open notebook has its id instead)
     $cellTables     { chat, notebook } -> <| "IDs" -> <| ExpressionUUID -> "c1", ... |>, "Next" -> the next number,
                     "Originals" -> what reading recorded for each id ($cellOriginals), "Seen" -> the ids of the cells
                     whose whole body the model was given (seeCells), "Structure" -> what $structuredNotebooks has
                     for the notebook, or None |>; the one used last is the last one, and at most $maxCellTables are
                     kept. The cells of a section that is one block (namedCells) have the name of the block as their id.
     $shownDiffs     { chat, notebook } -> what the chat's turn has shown in an open notebook so far (showInPlace):
                     <| "Options" -> the notebook's own stylesheet and dynamic expression, "Order" -> the
                     ExpressionUUIDs of its cells after the last show, "Cells" -> ExpressionUUID -> <| "Kind" ->
                     "Changed" | "Inserted" | "Deleted", "Cell" -> the cell as it was shown, "Of" -> the ExpressionUUID
                     of the cell that the model changed, and "Partly" -> True for a cell that the user resolved some of
                     the changes of |> for the cells that show a change, "Note" -> what the model
                     is told next about what the user did with them (userChanges) |>. Dropped when the turn ends
                     (showChatEdits); at most $maxCellTables are kept.
   Known edge case: the snapshots are hidden notebooks in the front end, which outlive a kernel restart (this state
   does not); they stay open, unused, until the front end quits, which deletes their files. *)
If[ ! AssociationQ @ $snapshots, $snapshots = <| |> ];
If[ ! IntegerQ @ $snapshotCount, $snapshotCount = 0 ];
If[ ! AssociationQ @ $cellTables, $cellTables = <| |> ];
If[ ! AssociationQ @ $shownDiffs, $shownDiffs = <| |> ];

(* What the result of a tool call starts with (toolResult, reportUserChanges) *)
$userChangesNote = "";

(* Whether withCellTable takes the cells that a result shows for seen: not for a context that is only made for the prompts
   of searches (contextFromSelectionData) *)
$recordSeenCells = True;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tools*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookToolsSupportedQ*)

(* Whether the notebook tools can work in this session: in a desktop kernel of 16.0+ whose front end makes snapshots
   (FrontEnd`NotebookSnapshot). The kernel's version alone is not enough: the stock 16.0.0 front end lacks the packet.
   Without snapshots, the edits are staged in another way ($stagedEdits, StagedNotebookEdits.wl).
   Checked whenever tools are selected (the tools' "Enabled"), so the front end is probed only once per session. Not
   memoized as a whole: the MX is built on 15.0 without a front end. *)
notebookToolsSupportedQ // beginDefinition;

notebookToolsSupportedQ[ ] := $stagedEdits || And[
    ! TrueQ @ $CloudEvaluation,
    sufficientVersionQ[ 16.0 ],
    $FrontEnd =!= Null,
    snapshotPacketQ[ ]
];

notebookToolsSupportedQ // endDefinition;


(* Probed once per session, at run time only (never while the MX is built, so that no value is saved in it) *)
snapshotPacketQ // beginDefinition;

snapshotPacketQ[ ] :=
    If[ TrueQ @ Wolfram`ChatbookInternal`$BuildingMX,
        False,
        snapshotPacketQ[ ] = snapshotPacketProbe[ ]
    ];

snapshotPacketQ // endDefinition;


(* A front end with the packet answers $Failed to a NotebookSnapshot call without its argument; one without it answers
   Null and reports the unknown packet in its Messages window, which pops up, so console messages are turned off for
   this front end session while it is probed (three front end calls, once per session). The session's own setting is
   Inherited afterwards (an edge case: a session-level ConsoleMessageAction someone set is not kept). *)
snapshotPacketProbe // beginDefinition;

snapshotPacketProbe[ ] := Internal`WithLocalSettings[
    CurrentValue[ $FrontEndSession, { MessageOptions, "ConsoleMessageAction" } ] = { },
    Quiet @ MathLink`CallFrontEnd @ FrontEnd`NotebookSnapshot[ ] === $Failed,
    CurrentValue[ $FrontEndSession, { MessageOptions, "ConsoleMessageAction" } ] = Inherited
];

snapshotPacketProbe // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookEditingQ*)

(* Whether a chat whose "NotebookEditing" setting has this value gets the tools where they are supported (selectTools).
   The user sets it with a checkbox on the Notebooks tab of the preferences. Notebook editing is on by default, except
   where it is a preview, which the user turns on. *)
notebookEditingQ // beginDefinition;
notebookEditingQ[ setting_ ] := Replace[ setting, Except[ True|False ] :> ! notebookEditingPreviewQ[ ] ];
notebookEditingQ // endDefinition;

(* Notebook editing is a preview where the front end makes no snapshots (StagedNotebookEdits.wl) *)
notebookEditingPreviewQ // beginDefinition;
notebookEditingPreviewQ[ ] := $stagedEdits;
notebookEditingPreviewQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Approval*)

(* Whether the edits of a notebook are applied without asking: its "AutoApplyNotebookEdits" setting, which it inherits
   from the session and from $FrontEnd. Then the end of the turn presses the button that applies them (Apply in the bar
   of StagedNotebookEdits.wl, Accept All in CellDiff's toolbar), since only the writes of that button are one correct
   Undo step. The user sets it with the menu of the bar and the toolbar (approvalMenu), with a checkbox in the
   preferences, and for one notebook in its Advanced Settings. It is read without the chat's cache of settings, so that
   a change that the user makes during the turn counts. After Stop, the edits wait for the user. *)
autoApplyEditsQ // beginDefinition;
autoApplyEditsQ[ nb_NotebookObject ] := ! chatStopRequestedQ[ ] && Block[ { $currentSettingsCache = None },
    TrueQ @ CurrentChatSettings[ nb, "AutoApplyNotebookEdits" ]
];
autoApplyEditsQ // endDefinition;


(* The menu of the bar and the toolbar, which starts at the narrowest scope that the setting is True for in the
   notebook (approvalChoice). A choice resets the setting for the notebook, the session and $FrontEnd, and sets it for
   the scope chosen (setEditApproval), so that the setting is what the menu says. The menu evaluates in the kernel of the
   bar or the toolbar, and its texts are plain strings (frontEndText): it is made in the chat's kernel. As the scope menu
   of the tool manager (scopeSelector), it is an ActionMenu whose label shows the choice and an arrow, in the look of
   the buttons beside it, which label gives (editsButtonFace, toolbarMenuLabel). The label shows the text of the choice
   (shown), which the front end draws by itself, without a kernel. A PaneSelector of the texts would also, but it puts
   them a pixel low in the toolbar. *)
approvalMenu // beginDefinition;

approvalMenu[ nb_NotebookObject, label_ ] := DynamicModule[ { shown = approvalText @ approvalChoice @ nb },
    Tooltip[
        ActionMenu[
            label @ Row @ { Dynamic[ shown, Evaluator -> None ], " \[DownPointer]" },
            Function[ scope,
                With[ { text = approvalText @ scope },
                    text :> (
                        Needs[ "Wolfram`Chatbook`" -> None ];
                        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "AutoApplyNotebookEdits", EvaluationNotebook[ ], scope ];
                        shown = text
                    )
                ]
            ] /@ { "Ask", "Always", "Session", "Notebook" },
            Appearance       -> "Frameless",
            BaselinePosition -> Baseline
        ],
        frontEndText[ "AutoApplyNotebookEditsTooltip" ]
    ]
];

approvalMenu // endDefinition;


approvalText // beginDefinition;
approvalText[ scope_String ] := frontEndText[ "AutoApplyNotebookEdits" <> scope ];
approvalText // endDefinition;


approvalChoice // beginDefinition;

approvalChoice[ nb_NotebookObject ] := SelectFirst[
    { "Notebook", "Session", "Always" },
    TrueQ @ CurrentValue[ approvalScope[ nb, # ], { TaggingRules, "ChatNotebookSettings", "AutoApplyNotebookEdits" } ] &,
    "Ask"
];

approvalChoice // endDefinition;


setEditApproval // beginDefinition;

setEditApproval[ nb_NotebookObject, choice_String ] := (
    Scan[ (CurrentChatSettings[ approvalScope[ nb, # ], "AutoApplyNotebookEdits" ] =.) &, { "Notebook", "Session", "Always" } ];
    If[ choice =!= "Ask", CurrentChatSettings[ approvalScope[ nb, choice ], "AutoApplyNotebookEdits" ] = True ];
);

setEditApproval // endDefinition;


approvalScope // beginDefinition;
approvalScope[ _, "Always" ] := $FrontEnd;
approvalScope[ _, "Session" ] := $FrontEndSession;
approvalScope[ nb_NotebookObject, "Notebook" ] := nb;
approvalScope // endDefinition;


(* A text of the front end as a plain string, in English if the front end doesn't have it: its resources can be older
   than the paclet in the kernel (see templatedToolCallLabels) *)
frontEndText // beginDefinition;
frontEndText[ name_String ] := Replace[ Quiet @ FrontEndResource[ "ChatbookStrings", name ], Except[ _String ] :> trPaclet @ name ];
frontEndText // endDefinition;


(* Presses a button of a cell that is attached to a notebook, as a click does. The evaluation of a "Queued" button waits
   for the one that presses it (e.g. the chat's turn). *)
pressButton // beginDefinition;

pressButton[ nb_NotebookObject, cell_CellObject, id_String ] :=
    MathLink`CallFrontEnd @ FrontEnd`TriggerControlBoxObject @ MathLink`CallFrontEnd @
        FrontEnd`BoxReferenceBoxObject[ FE`BoxReference[ nb, { { id } } ], FE`SearchStart -> cell, FE`SearchStop -> cell ];

pressButton // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Descriptions*)

(* Every request of a chat that has the tools carries these texts and the help of the parameters, so they are short.
   How to read the cell syntax is a base prompt component ("CellSyntax" in Prompting.wl), and how to write it is in
   WriteCells' description. A chat that has ReadCells does not get NotebookReader (selectTools): ReadCells reads the
   user's selection for it (cells "selection"), so its description has what NotebookReader's says about that read: only
   when it is needed. That is said of the selection read alone, since cells are read before an edit as often as
   needed. *)
$listNotebooksDescription = "\
Lists the user's open notebooks, front to back, and this chat's snapshots, as JSON {notebooks: [{id, title, file, \
modified, cells, current, snapshot}], snapshots: [{notebook, title, source, edited}]}. current marks the notebook the \
user is working in.";

$openNotebookDescription = "\
Reads a notebook other than the user's: an open notebook or a .nb file, or without notebook a new, empty one. Gives \
its cells (an outline if they are many) and its name for the other tools: the id of an open notebook, or the handle \
(s1, s2, ...) of the hidden snapshot that a file or a new notebook is opened as.";

$getOutlineDescription = "\
Gives one line for each cell of a notebook: its id, its style and the start of its content. A long notebook comes in \
parts (offset, limit).";

$readCellsDescription = "\
Reads cells of a notebook in the cell syntax: the given ones, or all. A long cell is cut (truncated='true') unless \
full is true. Cells that the notebook context showed have the same ids and text here and need not be read again. \
cells \"selection\" gives the cells around the user's selection in their notebook as they are now, with the selection \
marked: the user can edit the notebook and move the selection at any time. Use \"selection\" only when you need to \
know where the user is now, not just because you were told that the notebook or the selection changed.";

$searchNotebookDescription = "\
Finds text in the cells of a notebook: a literal string, or with regex true a regular expression (PCRE), in each \
cell's content as ReadCells shows it. Gives one line per match: id (style) line:column: the line.";

$editInCellDescription = "\
Edits the content of one cell by exact text replacement: each edit replaces oldText, which must occur exactly count \
times (default 1) in the cell's content, with newText. The cell's id and text can be taken directly from the \
notebook context or ReadCells. The edits apply in order, all or none, in a hidden snapshot (the user then accepts \
or rejects its edits). Gives the cell as it now reads.";

$writeCellsDescription = "\
Writes cells of a notebook, in a hidden snapshot (the user then accepts or rejects its edits). cells is cell \
tags in the cell syntax and nothing else, with the cell ids of the notebook context and ReadCells. \
<cell id='c3'>new content</cell> replaces the content of c3: keep its <RawBoxes> and links as they are, and read a \
cell that you have not seen whole first. <cell id='c3' CellTags=''/> changes attributes only: those you leave out \
keep their values, and an empty one is removed. <cell style='Text' after='c5'>...</cell> is a new cell after c5 (or \
before='c1'; these are attributes of the tag, not parameters). Without them it comes after the cell before it in \
cells, or at the end. <cell id='c5'/> changes nothing: it marks a place, or names a cell for evaluate. \
<cell id='c7' before='c2'/> moves c7 as it is: never delete and rewrite a cell to move it. \
<cell id='c9' delete='true'/> deletes it. In a text cell, math is $$...$$ (in a code cell it is code; a displayed \
formula is <cell style='DisplayFormula'>$$...$$</cell>), <MakeBoxes>expr</MakeBoxes> typesets an expression in place \
without evaluating it and <ToBoxes>expr</ToBoxes> evaluates it first. Outputs are never written by hand: \
evaluate: true evaluates the code cells this call writes or names and replaces their outputs. All of it applies or \
nothing does. Gives the ids of the cells it wrote and where the new ones are.";

$closeNotebookDescription = "Closes a snapshot and discards its edits, without showing them to the user.";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Parameters*)
parameter // beginDefinition;

parameter[ name_String, interpreter_, help_String ] := parameter[ name, interpreter, help, False ];

parameter[ name_String, interpreter_, help_String, required_ ] :=
    name -> <| "Interpreter" -> interpreter, "Help" -> help, "Required" -> required |>;

parameter // endDefinition;

(* What the reading and editing tools take as notebook, and what CloseNotebook takes *)
$notebookParameter = parameter[
    "notebook",
    "String",
    "A notebook id or snapshot handle, e.g. s1 (default: the snapshot or edited notebook, else the user's)"
];

$snapshotParameter = parameter[ "notebook", "String", "A snapshot handle, e.g. s1 (default: the open snapshot)" ];

$cellsParameter = parameter[ "cells", "String", "Cell ids and ranges, e.g. \"c3, c10-c20\" (default: all cells)" ];

$evaluateParameter = parameter[
    "evaluate",
    "Boolean",
    "Evaluate the code cells this call writes and replace their outputs (default false)"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Specifications*)

(* The function of a tool: LLMTool gives it the arguments as an Association *)
toolFunction // beginDefinition;
toolFunction[ name_String, function_ ] := toolResult[ name, function @ toolArguments @ # ] &;
toolFunction // endDefinition;

(* The tools' specifications, in the order the tools are listed (Tools/DefaultToolDefinitions/NotebookTools.wl adds
   Chatbook's keys). Required parameters come first: the Simple tool method reads values without names in this order.
   It splits a value of several lines where a line starts with the name of a parameter, which is why WriteCells has
   few parameters. LLMTool interprets EditInCell's edits with Interpreter, whose first CompoundElement interpretation
   in a session takes about 0.5-1 s: that comes with the first such call, after the first token. *)
$notebookToolSpecs = <|
    "ListNotebooks" -> <|
        "DisplayName" -> "List Notebooks",
        "Description" -> $listNotebooksDescription,
        "Function"    -> toolFunction[ "ListNotebooks", listNotebooks ],
        "Parameters"  -> { }
    |>,
    "OpenNotebook" -> <|
        "DisplayName" -> "Open Notebook",
        "Description" -> $openNotebookDescription,
        "Function"    -> toolFunction[ "OpenNotebook", openNotebook ],
        "Parameters"  -> {
            parameter[
                "notebook",
                "String",
                "An open notebook (its id, window title or file) or the path of a .nb file (default: a new notebook)"
            ]
        }
    |>,
    "GetOutline" -> <|
        "DisplayName" -> "Get Outline",
        "Description" -> $getOutlineDescription,
        "Function"    -> toolFunction[ "GetOutline", getOutline ],
        "Parameters"  -> {
            $notebookParameter,
            parameter[ "offset", "Integer", "The number of the first cell (default 1)" ],
            parameter[ "limit", "Integer", "The largest number of cells (default 300)" ]
        }
    |>,
    "ReadCells" -> <|
        "DisplayName" -> "Read Cells",
        "Description" -> $readCellsDescription,
        "Function"    -> toolFunction[ "ReadCells", readCells ],
        (* cells is first, so that a value without a name is cells with the Simple tool method ("/nb_cells" and then
           "selection" or "c3-c5"). Only here does cells take "selection" (selectionReadQ): *)
        "Parameters"  -> {
            parameter[
                "cells",
                "String",
                "Cell ids and ranges, e.g. \"c3, c10-c20\", or \"selection\" (default: all cells)"
            ],
            $notebookParameter,
            parameter[ "full", "Boolean", "Show long cells whole (default false)" ]
        }
    |>,
    "SearchNotebook" -> <|
        "DisplayName" -> "Search Notebook",
        "Description" -> $searchNotebookDescription,
        "Function"    -> toolFunction[ "SearchNotebook", searchNotebook ],
        "Parameters"  -> {
            parameter[ "query", "String", "The text to find, or a regular expression with regex true", True ],
            $notebookParameter,
            parameter[ "regex", "Boolean", "Whether query is a regular expression (default false)" ],
            $cellsParameter,
            parameter[ "styles", "String", "Cell styles to search, e.g. \"Input, Text\" (default: all styles)" ],
            parameter[ "limit", "Integer", "The largest number of matches to show (default 50)" ]
        }
    |>,
    "EditInCell" -> <|
        "DisplayName" -> "Edit In Cell",
        "Description" -> $editInCellDescription,
        "Function"    -> toolFunction[ "EditInCell", editInCell ],
        "Parameters"  -> {
            parameter[ "cell", "String", "The id of the cell, e.g. c3", True ],
            parameter[
                "edits",
                RepeatingElement @ CompoundElement @ <| "oldText" -> "String", "newText" -> "String", "count" -> "Integer" |>,
                "A JSON array of {oldText, newText, count}, e.g. [{\"oldText\": \"x^2\", \"newText\": \"x^3\"}]",
                True
            ],
            $notebookParameter,
            $evaluateParameter
        }
    |>,
    "WriteCells" -> <|
        "DisplayName" -> "Write Cells",
        "Description" -> $writeCellsDescription,
        "Function"    -> toolFunction[ "WriteCells", writeCells ],
        "Parameters"  -> {
            parameter[ "cells", "String", "The cells, as cell tags in the cell syntax", True ],
            $notebookParameter,
            $evaluateParameter
        }
    |>,
    "CloseNotebook" -> <|
        "DisplayName" -> "Close Notebook",
        "Description" -> $closeNotebookDescription,
        "Function"    -> toolFunction[ "CloseNotebook", closeNotebook ],
        "Parameters"  -> { $snapshotParameter }
    |>
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Results and Errors*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolResult*)

(* The result of a tool: the text that eval gives, or an error result (toolFailure) for an error text thrown by
   toolError or for an internal failure (Chatbook's failures are caught by catchAlways). Aborts are not caught: the
   caller decides what an aborted tool call gives. Either starts with what the user changed of the chat's shown edits
   since the last call ($userChangesNote, see reportUserChanges). *)
toolResult // beginDefinition;
toolResult // Attributes = { HoldRest };

toolResult[ name_String, eval_ ] := Block[ { $userChangesNote = "" },
    withUserChangesNote @ Replace[
        Catch[ catchAlways @ eval, $toolErrorTag, toolFailure @ #1 & ],
        {
            text_String            :> text,
            failure: $$toolFailure :> failure,
            _                      :> toolFailure[ "The " <> name <> " tool failed because of an internal error in Chatbook." ]
        }
    ]
];

toolResult // endDefinition;

$$toolFailure = KeyValuePattern @ { "Result" -> Failure[ "NotebookToolError", _Association ], "String" -> _String };


withUserChangesNote // beginDefinition;
withUserChangesNote[ result_ ] /; $userChangesNote === "" := result;
withUserChangesNote[ text_String ] := $userChangesNote <> "\n\n" <> text;
withUserChangesNote[ failure: $$toolFailure ] := toolFailure[ $userChangesNote <> "\n\n" <> failure[ "String" ] ];
withUserChangesNote // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolFailure*)

(* An error result: Chatbook gives the model the "String" (as for FileReader's errors); the message template of the
   Failure only shows the text as it is *)
toolFailure // beginDefinition;

toolFailure[ message_String ] := <|
    "Result" -> Failure[ "NotebookToolError", <| "MessageTemplate" -> "`1`", "MessageParameters" -> { message } |> ],
    "String" -> message
|>;

toolFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolError*)

(* Ends the tool with an error text for the model; template slots `1`, `2`, ... are filled with the arguments *)
toolError // beginDefinition;
toolError[ message_String ] := Throw[ message, $toolErrorTag ];
toolError[ template_String, args__ ] := toolError @ TemplateApply[ StringTemplate @ template, { args } ];
toolError // endDefinition;


(* An argument of the model in an error message: quoted, and shortened if it is long *)
quoted // beginDefinition;
quoted[ s_String ] := StringJoin[
    "\"",
    If[ StringLength @ s > $maxQuotedLength, StringTake[ s, $maxQuotedLength ] <> "...", s ],
    "\""
];
quoted[ other_ ] := quoted @ ToString[ other, InputForm ];
quoted // endDefinition;


requireFrontEnd // beginDefinition;

requireFrontEnd[ ] := If[ $FrontEnd === Null,
    toolError[ "The Wolfram front end is not available in this kernel, so its notebooks can't be reached." ]
];

requireFrontEnd // endDefinition;


(* The message of a Failure as plain text: its template with its parameters (Failure's own "Message" formats them as
   boxes). The first parameter of a failure of evaluateToBoxes is what it is about: name is put in its place. *)
failureMessage // beginDefinition;

failureMessage[ Failure[ tag_, data: KeyValuePattern[ "MessageParameters" -> { _, rest___ } ] ], name_String ] :=
    failureMessage @ Failure[ tag, <| data, "MessageParameters" -> { name, rest } |> ];

failureMessage[ failure_, _ ] := failureMessage @ failure;

failureMessage[ Failure[ _, KeyValuePattern @ { "MessageTemplate" -> template_String, "MessageParameters" -> parameters: { __ } } ] ] :=
    Replace[ Quiet @ TemplateApply[ StringTemplate @ template, parameters ], Except[ _String ] -> template ];

failureMessage[ Failure[ _, KeyValuePattern[ "MessageTemplate" -> template_String ] ] ] := template;
failureMessage[ _ ] := "";

failureMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Arguments*)

(* LLMTool interprets the values. The Simple tool method gives "" for the optional parameters a call leaves out, and
   LLMTool Missing["NoInput"]: those are left out here (no parameter takes "" as a value). *)
toolArguments // beginDefinition;
toolArguments[ args_Association ] := Select[ args, ! MissingQ @ # && (! StringQ @ # || StringTrim @ # =!= "") & ];
toolArguments // endDefinition;


missingArgument // beginDefinition;
missingArgument[ name_String ] := toolError[ "The parameter `1` is missing or empty.", name ];
missingArgument // endDefinition;


(* A required string argument, trimmed *)
stringArgument // beginDefinition;
stringArgument[ s_String, _String ] := StringTrim @ s;
stringArgument[ _, name_String ] := missingArgument @ name;
stringArgument // endDefinition;


(* A positive whole number, or the default if it is not given *)
countArgument // beginDefinition;
countArgument[ _Missing, _String, default_Integer ] := default;
countArgument[ n_Integer? Positive, _String, _ ] := n;
countArgument[ other_, name_String, _ ] :=
    toolError[ "The parameter `1` must be a positive whole number, not `2`.", name, quoted @ other ];
countArgument // endDefinition;


booleanArgument // beginDefinition;
booleanArgument[ _Missing, _String ] := False;
booleanArgument[ b: True | False, _String ] := b;
booleanArgument // endDefinition;


(* The items of a list argument (cell ids, styles): separated by commas or semicolons (for cell ids also white space);
   brackets and quotes (a JSON array given as a string) are ignored. LLMTool lets a list of strings through for a
   string (the JSON array of a native call), which is the same items. *)
listArgument // beginDefinition;

listArgument[ s_String, separators_ ] := DeleteDuplicates @ Select[
    StringTrim @ StringSplit[ s, (separators | "[" | "]" | "\"" | "'" | "`").. ],
    # =!= "" &
];

listArgument[ items: { ___String }, separators_ ] := listArgument[ StringRiffle[ items, "," ], separators ];

listArgument // endDefinition;


(* EditInCell's edits as { { oldText, newText, count }, ... }. The notebook context shows the markers of a selection in
   a body. No body has them as it is read, so they are taken out of oldText. What a marker in newText is, the writer
   decides (docs/cell-syntax.md). *)
editsArgument // beginDefinition;

editsArgument[ edits: { __Association } ] := MapIndexed[ editArgument[ #1, First @ #2 ] &, edits ];

editsArgument[ _ ] :=
    toolError[ "The parameter edits must be a list of edits {oldText, newText, count}, e.g. [{\"oldText\": \"a\", \"newText\": \"b\"}]." ];

editsArgument // endDefinition;


editArgument // beginDefinition;

editArgument[ edit_Association, i_Integer ] := With[
    {
        old = Replace[ edit[ "oldText" ], s_String :> StringDelete[ s, $leftSelectionIndicator | $rightSelectionIndicator ] ],
        new = edit[ "newText" ]
    },
    If[ ! StringQ @ old || old === "",
        toolError[ "Edit `1` has no oldText. To insert text, give the text next to it as oldText and both as newText.", i ]
    ];
    If[ ! StringQ @ new, toolError[ "Edit `1` has no newText (\"\" deletes oldText).", i ] ];
    { old, new, countArgument[ Lookup[ edit, "count", Missing[ ] ], "count", 1 ] }
];

editArgument // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Front End*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookFrontEnd*)

(* What the tools do with a notebook in the front end (tests replace this function with a made-up front end):
     notebookFrontEnd[ "Snapshot", source ]                   the hidden snapshot's NotebookObject, or $Failed; source: a
                                                              NotebookObject, a file or None. Its cells have the
                                                              ExpressionUUIDs of the source's.
     notebookFrontEnd[ "Excluded", nb ]                       whether the notebook's own settings exclude it from chats
                                                              (a snapshot of a file has the settings of the file)
     notebookFrontEnd[ "Open", nb ]                           whether its window is still open. The front end resolves
                                                              the NotebookObject of a closed notebook by the
                                                              ExpressionUUID that its file has, which copies of the file
                                                              share, so the other methods may act on an open copy. The
                                                              window is the second element of nb: Save As changes the
                                                              first and keeps the window.
     notebookFrontEnd[ "Cells", nb ]                          its cells in order: { CellObject[ uuid, ... ], ... }
     notebookFrontEnd[ "Cells", nb, style ]                   those of them that have the style
     notebookFrontEnd[ "Type", nb ]                           the resource type of a definition notebook, or a Missing
     notebookFrontEnd[ "StylesAndTags", nb, { cell, ... } ]   { the mainStyle of each cell, the list of its tags }
     notebookFrontEnd[ "Read", nb, { cell, ... } ]            their Cell expressions
     notebookFrontEnd[ "Locks", nb, { cell, ... } ]           { Editable, Deletable } of each cell, as the front end
                                                              resolves them
     notebookFrontEnd[ "NotebookLocks", nb ]                  { Editable, Deletable } of the notebook, as the front end
                                                              resolves them
     notebookFrontEnd[ "Write", nb, { write, ... } ]          applies the writes in order; $Failed if one can't be applied.
                                                              Cells are named by their ExpressionUUIDs:
                                                                { "Replace", uuid, Cell[ ... ] }
                                                                { "Insert", uuid | None, "After" | "Before", { Cell[ ... ], ... } }
                                                                { "Delete", { uuid, ... } }
                                                              A cell that is written has its ExpressionUUID as an option,
                                                              which the front end keeps (a move is a "Delete" and an
                                                              "Insert" of the cell). None stands for an empty notebook.
     notebookFrontEnd[ "Close", nb ]                          closes the snapshot; the front end deletes its file
     notebookFrontEnd[ "ShowDiff", source, snapshot, edited, start, shown ]
                                                              shows the edits of a snapshot of an open notebook in the
                                                              notebook, cell by cell, keeping the changes that it shows
                                                              already (showDiffInPlace). edited are the ExpressionUUIDs
                                                              of the cells that calls changed, start those of the
                                                              snapshot's cells when it was made, and shown what the
                                                              turn showed in the notebook so far ($shownDiffs), which
                                                              it gives updated (or a Failure).
     notebookFrontEnd[ "ShowDiff", file, snapshot, edited ]   shows a file as a comparison against the snapshot, of
                                                              which only the cells that changed are read. Gives the
                                                              number of cells that then show a change, or
                                                              Failure[ "InvalidSnapshot", ... ] if the comparison takes
                                                              all of the snapshot's cells (showNotebookDiff).
     notebookFrontEnd[ "ShowDiff", file, notebook ]           the same against a Notebook expression. A source None is
                                                              a new notebook, which is shown as it is.
     notebookFrontEnd[ "FinishDiff", nb, options ]            when the turn ends: gives a notebook that shows changes
                                                              CellDiff's toolbar, and one whose changes the user has
                                                              all resolved its own options back (finishShownDiff)
   The writes of one call are applied one after another, so a failure of the front end in one of them leaves the ones
   before it applied. The model's text is converted and checked before the first write, which leaves little to fail.
   NotebookGet is not used on a snapshot: for a hidden notebook it leaves out the cells after a cell that NotebookWrite
   wrote inside a cell group (a front end defect, also of 16.0.0). *)
notebookFrontEnd // beginDefinition;

notebookFrontEnd[ "Snapshot", source_ ] :=
    Quiet @ MathLink`CallFrontEnd @ FrontEnd`NotebookSnapshot @ source;

notebookFrontEnd[ "Excluded", nb_NotebookObject ] :=
    chatExcludedQ @ Quiet @ AbsoluteCurrentValue[ nb, { TaggingRules, "ChatNotebookSettings" } ];

notebookFrontEnd[ "Open", NotebookObject[ _String, window_String, ___ ] ] :=
    MemberQ[ Notebooks[ ], NotebookObject[ _, window, ___ ] ];
notebookFrontEnd[ "Open", nb_NotebookObject ] := MemberQ[ Notebooks[ ], nb ];

notebookFrontEnd[ "Cells", nb_NotebookObject ] := Quiet @ Cells @ nb;
notebookFrontEnd[ "Cells", nb_NotebookObject, style_ ] := Quiet @ Cells[ nb, CellStyle -> style ];
notebookFrontEnd[ "Read", _NotebookObject, cells: { __CellObject } ] := Quiet @ NotebookRead @ cells;
notebookFrontEnd[ "Type", nb_NotebookObject ] := Quiet @ definitionNotebookType @ nb;

notebookFrontEnd[ "StylesAndTags", _NotebookObject, cells: { __CellObject } ] := Quiet @ {
    mainStyle @ Flatten @ { # } & /@ CurrentValue[ cells, "CellStyle" ],
    Flatten @ { # } & /@ CurrentValue[ cells, CellTags ]
};

notebookFrontEnd[ "Locks", _NotebookObject, cells: { __CellObject } ] :=
    Quiet @ Transpose @ { AbsoluteCurrentValue[ cells, Editable ], AbsoluteCurrentValue[ cells, Deletable ] };

notebookFrontEnd[ "NotebookLocks", nb_NotebookObject ] :=
    Quiet @ { AbsoluteCurrentValue[ nb, Editable ], AbsoluteCurrentValue[ nb, Deletable ] };

notebookFrontEnd[ "Write", nb_NotebookObject, writes_List ] := Quiet @ Block[ { $writeCells = uuidCells @ nb },
    Catch[ Scan[ frontEndWrite[ nb, # ] &, writes ], $writeTag ]
];

notebookFrontEnd[ "Close", nb_NotebookObject ] := Quiet @ NotebookClose @ nb;

notebookFrontEnd[ "ShowDiff", source_NotebookObject, snapshot_NotebookObject, edited_List, start_List, shown_Association ] :=
    showDiffInPlace[ source, snapshot, edited, start, shown ];

notebookFrontEnd[ "ShowDiff", source_, snapshot_NotebookObject, edited_List ] := showNotebookDiff[ source, snapshot, edited ];
notebookFrontEnd[ "ShowDiff", source_, notebook_Notebook ] := showNotebookDiff[ source, notebook ];
notebookFrontEnd[ "FinishDiff", nb_NotebookObject, options_ ] := finishShownDiff[ nb, options ];

notebookFrontEnd // endDefinition;


frontEndWrite // beginDefinition;

frontEndWrite[ nb_, { "Replace", uuid_String, cell_Cell } ] := With[ { old = uuidCell[ nb, uuid ] },
    FrontEndExecute @ { unlockPacket @ old, FrontEnd`NotebookWrite[ old, cell, All ] };
    KeyDropFrom[ $writeCells, uuid ];
    rememberSelectedCells @ nb
];

frontEndWrite[ nb_, { "Delete", uuids: { __String } } ] := With[ { old = uuidCell[ nb, # ] & /@ uuids },
    FrontEndExecute @ { unlockPacket /@ old, FrontEnd`NotebookDelete @ old };
    KeyDropFrom[ $writeCells, uuids ]
];

frontEndWrite[ nb_, { "Insert", anchor_, position: "After" | "Before", cells: { __Cell } } ] := (
    If[ StringQ @ anchor,
        SelectionMove[ uuidCell[ nb, anchor ], Symbol @ position, Cell ],
        SelectionMove[ nb, After, Notebook ]
    ];
    NotebookWrite[ nb, cells, All ];
    rememberSelectedCells @ nb
);

frontEndWrite // endDefinition;


(* What goes before a write to a cell, or its deletion: the front end does not delete a cell that is not deletable, so a
   write would leave the old cell next to the new one. The new cell has the options that it is written with, so it is as
   locked as it says itself. What the model may do to such a cell is checked before (requireUnlocked). It can still be
   deleted here: if the model moves the cells around it, inPlaceSets can take this one for the cell that moved. *)
unlockPacket // beginDefinition;
unlockPacket[ cell_CellObject ] := FrontEnd`SetOptions[ cell, Deletable -> True ];
unlockPacket // endDefinition;


(* The writes of one call find their cells in $writeCells, which has the CellObjects of the notebook by their
   ExpressionUUIDs (the first cell of an ExpressionUUID that more than one cell has), from one Cells call. A cell keeps
   its CellObject while other cells are written. A cell that is written gets another one, which is taken from the
   selection that the write leaves. The old one must not be used: the front end resolves it by its ExpressionUUID,
   which can give the cell of the source that the snapshot is a copy of. A cell that $writeCells does not have is
   looked up with another Cells call. *)
uuidCell // beginDefinition;

uuidCell[ nb_NotebookObject, uuid_String ] :=
    Lookup[ $writeCells, uuid, Lookup[ $writeCells = uuidCells @ nb, uuid, Throw[ $Failed, $writeTag ] ] ];

uuidCell // endDefinition;


uuidCells // beginDefinition;
uuidCells[ nb_NotebookObject ] := Association @ Reverse @ cellsByUUID @ Cells @ nb;
uuidCells // endDefinition;


rememberSelectedCells // beginDefinition;
rememberSelectedCells[ nb_NotebookObject ] := AssociateTo[ $writeCells, cellsByUUID @ SelectedCells @ nb ];
rememberSelectedCells // endDefinition;


cellsByUUID // beginDefinition;
cellsByUUID[ cells_ ] := Cases[ cells, cell: CellObject[ uuid_String, ___ ] :> uuid -> cell ];
cellsByUUID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*showNotebookDiff*)

(* Shows a source (an open notebook, or a file) as a comparison, in the notebook itself.
   - CellDiff's ShowNotebookDiff[ source, snapshot, "Lines", edited ] reads only the cells that changed: the edited
     ones, and those that only one of the two notebooks has (it knows them by their ExpressionUUIDs). That takes the
     same time for a small notebook and for one with a gigabyte of graphics. If the cells do not line up (cells moved,
     or most cells changed), it compares the whole notebooks instead and would NotebookGet the snapshot, which gives a
     wrong notebook (see notebookFrontEnd). NotebookGet is kept from giving the snapshot, so CellDiff then gives
     Failure[ "InvalidSnapshot", ... ], before it has written anything.
   - ShowNotebookDiff[ source, notebook, "Lines" ] compares the whole source against a Notebook expression, whose
     cells it pairs with the source's by their ExpressionUUIDs. It hashes every cell of both: 1.9 s for 790 cells, and
     33 s for a notebook of 57 MB.
   A new notebook has nothing to compare with: its content is shown as a notebook. *)
showNotebookDiff // beginDefinition;

showNotebookDiff[ source_, snapshot_NotebookObject, edited_List ] := shownDiff[
    source,
    Function[ notebook,
        Internal`InheritedBlock[ { NotebookGet },
            Unprotect @ NotebookGet;
            PrependTo[ DownValues @ NotebookGet, HoldPattern @ NotebookGet[ snapshot, ___ ] :> $Failed ];
            Protect @ NotebookGet;
            notebookDiffFunction[ ][ notebook, snapshot, "Lines", edited ]
        ]
    ]
];

showNotebookDiff[ None, notebook_Notebook ] := NotebookPut @ notebook;
showNotebookDiff[ source_, notebook_Notebook ] := shownDiff[ source, notebookDiffFunction[ ][ #, notebook, "Lines" ] & ];

showNotebookDiff // endDefinition;


(* What show gives for the notebook of a source, if that is a Failure, and else the number of cells that show a change
   afterwards. A file is opened here, so that the options of its notebook are known before the comparison.
   CellDiff marks no cell if the edits only changed cell tags, which it applies as they are, or cell labels, which
   it does not compare, or if the notebook already had the changes. There is then no toolbar that would give the
   notebook its stylesheet and its dynamic expression back, as Accept All and Reject All do, so that is done here. *)
shownDiff // beginDefinition;

shownDiff[ source_, show_ ] := Module[ { notebook, options, result, marked },
    notebook = Replace[ source, file_String /; FileExistsQ @ file :> NotebookOpen @ file ];
    options  = If[ MatchQ[ notebook, _NotebookObject ], Options[ notebook, { StyleDefinitions, NotebookDynamicExpression } ], { } ];
    result   = show @ notebook;
    If[ ! MatchQ[ result, _NotebookObject ], Return[ result, Module ] ];
    marked = Length @ Cells[ result, CellTags -> $diffTag ];
    If[ marked === 0, SetOptions[ result, options ] ];
    marked
];

shownDiff // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*showDiffInPlace*)

(* Shows the edits of one tool call's snapshot of an open notebook in the notebook, cell by cell, while the chat goes
   on (showToolCallEdits). CellDiff's own show can't do this more than once per notebook: it refuses a notebook that
   shows a comparison, and would compare against the model's first edit rather than the original. Here only the cells
   that the call changed, made, moved or deleted are read and written, as CellDiff's cells that show a change
   (inPlaceWrites), and a cell that shows a change already keeps the original that it shows (its CellDiff payload).
   - The cells keep the snapshot's ExpressionUUIDs, so the cell ids stay as they are for the model. A cell that only
     shows a deletion keeps the ExpressionUUID of the deleted cell, and the tools hide it (notebookCells).
   - All writes go to the front end as one list of packets, which leave the selection and the scroll position alone:
     NotebookWrite to a CellObject, or to NotebookLocationSpecifier[ cell, "After" | "Before" ] with None, and
     NotebookDelete of a CellObject.
   - The first show of the chat's turn gives the notebook CellDiff's colors (its stylesheet with CellDiff's styles),
     and records the options to restore. The toolbar with Accept All and Reject All only comes when the turn ends
     (finishShownDiff): its buttons are queued kernel evaluations, which would wait for the chat and then act on what
     is shown by then. For the same reason, the toolbar of an earlier comparison goes at the first show of the turn,
     and the options that it restores are the ones recorded (toolbarOptions). The FE's own controls of each cell and
     each change work while the chat goes on.
   shown is what the chat's turn has shown in the notebook so far (see $shownDiffs), which this gives updated, or a
   Failure if a cell has no ExpressionUUID.
   Known edge cases: a cell that the user accepts or rejects while the call runs, and that the call changed too, keeps
   what the user made of it (the call's change of it is not shown). Text that the user types into a cell that shows a
   change while the call runs is lost if the call changed the cell too. *)
showDiffInPlace // beginDefinition;

showDiffInPlace[ nb_NotebookObject, snapshot_NotebookObject, edited_List, start_List, shown_Association ] := Module[
    { cells, objects, sObjects, current, sets, nCells, sCells, plan, options, packets, written },
    cells = { Cells @ nb, Cells @ snapshot };
    { objects, sObjects } = Association @* cellsByUUID /@ cells;
    If[ Length /@ { objects, sObjects } =!= Length /@ cells,
        Return[ Failure[ "NoUUIDs", <| "MessageTemplate" -> "a cell has no ExpressionUUID, or two have the same." |> ], Module ]
    ];
    current = Keys @ objects;
    (* the cells that only show a deletion are left alone (the model can't move them, see pendingDeletions): *)
    sets    = inPlaceSets[ current, start, Keys @ sObjects, edited, Keys @ Select[ Lookup[ shown, "Cells", <| |> ], #[ "Kind" ] === "Deleted" & ] ];
    nCells  = readByUUID[ objects, Join[ sets[ "Changed" ], sets[ "Deleted" ], sets[ "Moved" ] ] ];
    sCells  = readByUUID[ sObjects, Join[ sets[ "Changed" ], sets[ "Moved" ], sets[ "New" ] ] ];
    plan    = inPlaceWrites[ current, sets, nCells, sCells ];
    options = Lookup[ shown, "Options", Missing[ ] ];
    packets = Join[
        (* the first cell that shows a change in the turn brings CellDiff's colors, unless the notebook shows an earlier
           comparison, which has them: its toolbar goes until the turn ends, since a click on Accept All or Reject All
           would also resolve the changes of this turn, and the options that it restores are the notebook's own: *)
        If[ MissingQ @ options && plan[ "Shown" ] =!= <| |>,
            options = Options[ nb, { StyleDefinitions, NotebookDynamicExpression } ];
            If[ FreeQ[ options, $toolbarTag ],
                { FrontEnd`SetOptions[ nb, StyleDefinitions -> cellDiff[ "CellDiffStyleDefinitions" ][
                    Lookup[ cellDiff[ "restoreOptions" ][ options ], StyleDefinitions ] ] ] },
                options = toolbarOptions @ options;
                FrontEnd`NotebookDelete[ #, AutoScroll -> False ] & /@ Cells[ nb, AttachedCell -> True, CellTags -> $toolbarTag ]
            ],
            { }
        ],
        Replace[
            plan[ "Insert" ],
            {
                { None, _, cells_ } :> Sequence[ FrontEnd`SelectionMove[ nb, After, Notebook, AutoScroll -> False ], FrontEnd`NotebookWrite[ nb, cells, None ] ],
                { anchor_, side_, cells_ } :> FrontEnd`NotebookWrite[ NotebookLocationSpecifier[ objects @ anchor, side ], cells, None ]
            },
            { 1 }
        ],
        { unlockPacket @ objects[ #1 ], FrontEnd`NotebookWrite[ objects[ #1 ], #2, None ] } & @@@ plan[ "Replace" ],
        { unlockPacket @ objects @ #, FrontEnd`NotebookDelete[ objects @ #, AutoScroll -> False ] } & /@ plan[ "Delete" ]
    ];
    If[ packets =!= { }, FrontEndExecute @ packets ];
    (* what a cell shows is recorded as the front end has it, which userChanges compares the cell with later (the
       front end can write a cell's content in another form, e.g. TextData[ "" ] as "") *)
    written = If[ plan[ "Shown" ] === <| |>,
        <| |>,
        With[ { after = Association @ cellsByUUID @ Cells @ nb }, readByUUID[ after, Intersection[ Keys @ plan[ "Shown" ], Keys @ after ] ] ]
    ];
    <|
        shown,
        If[ MissingQ @ options, <| |>, <| "Options" -> options |> ],
        "Order" -> plan[ "Order" ],
        "Cells" -> Join[
            KeyDrop[ Lookup[ shown, "Cells", <| |> ], plan[ "Written" ] ],
            Association @ KeyValueMap[ #1 -> If[ KeyExistsQ[ written, #1 ], <| #2, "Cell" -> written @ #1 |>, #2 ] &, plan[ "Shown" ] ]
        ]
    |>
];

showDiffInPlace // endDefinition;


(* The notebook's own stylesheet and dynamic expression, from the options of a notebook that shows a comparison with
   CellDiff's toolbar: what the toolbar's buttons restore (its dynamic expression has the toolbar) *)
toolbarOptions // beginDefinition;

toolbarOptions[ options_List ] := FirstCase[
    options,
    HoldPattern @ SetOptions[ _, restore: { StyleDefinitions -> _, NotebookDynamicExpression -> _ } ] :> restore,
    cellDiff[ "restoreOptions" ][ options ],
    Infinity
];

toolbarOptions // endDefinition;


(* The Cell expressions of the cells of some ExpressionUUIDs, read in one call *)
readByUUID // beginDefinition;
readByUUID[ _, { } ] := <| |>;
readByUUID[ objects_Association, uuids_List ] := AssociationThread[ uuids -> NotebookRead @ Lookup[ objects, uuids ] ];
readByUUID // endDefinition;


(* What a call did to a snapshot, from the ExpressionUUIDs of the cells: current of the notebook now, start of the
   snapshot when it was made, final of the snapshot now, and edited those of the cells that a call replaced. Cells that
   the user added to the notebook while the call ran are not in start, and are left alone.
     "Changed"  cells that the call replaced, which stay in their place
     "Deleted"  cells that the call deleted
     "Moved"    cells that the call moved: those of start and final that are not in the longest run of cells that keep
                their order (the run that LongestOrderedSequence gives)
     "New"      cells that the call made
     "Runs"     the moved and new cells in their order, in runs: { anchor, "After" | "Before", { uuid, ... } }, where
                anchor is the cell before the run that stays in its place (else the one after it), or None if no cell
                stays and the notebook is empty
   A cell of start and final that is no longer in the notebook (the user accepted or rejected it while the call ran) is
   left out. The cells of hidden (those that only show a deletion) are left alone, like cells that the user added: they
   are no cells of the model, but a tie of runs could otherwise take one for moved. *)
inPlaceSets // beginDefinition;

inPlaceSets[ current_List, start_List, final_List, edited_List, hidden_List ] :=
    With[ { hiddenQ = AssociationThread[ hidden -> True ] },
        inPlaceSets[ current, Select[ start, ! KeyExistsQ[ hiddenQ, # ] & ], Select[ final, ! KeyExistsQ[ hiddenQ, # ] & ], edited ]
    ];

inPlaceSets[ current_List, start_List, final_List, edited_List ] := Module[
    { inNotebook, inStart, inFinal, index, common, kept, keptQ, moved, new, runs, last, run },
    { inNotebook, inStart, inFinal } = AssociationThread[ # -> True ] & /@ { current, start, final };
    index  = AssociationThread[ current -> Range @ Length @ current ];
    common = Select[ final, KeyExistsQ[ inStart, # ] && KeyExistsQ[ inNotebook, # ] & ];
    kept   = current[[ LongestOrderedSequence @ Lookup[ index, common ] ]];
    keptQ  = AssociationThread[ kept -> True ];
    moved  = Select[ common, ! KeyExistsQ[ keptQ, # ] & ];
    new    = Select[ final, ! KeyExistsQ[ inStart, # ] & ];
    runs   = { };
    last   = None;
    run    = { };
    Do[
        Which[
            KeyExistsQ[ keptQ, uuid ],
                If[ run =!= { }, AppendTo[ runs, If[ last === None, { uuid, "Before", run }, { last, "After", run } ] ] ];
                last = uuid;
                run  = { },
            KeyExistsQ[ inStart, uuid ] && ! KeyExistsQ[ inNotebook, uuid ],
                Null,
            True,
                AppendTo[ run, uuid ]
        ],
        { uuid, final }
    ];
    If[ run =!= { },
        AppendTo[ runs, Which[ last =!= None, { last, "After", run }, current =!= { }, { Last @ current, "After", run }, True, { None, "After", run } ] ]
    ];
    <|
        "Changed" -> Select[ kept, MemberQ[ edited, # ] & ],
        "Deleted" -> Select[ start, KeyExistsQ[ inNotebook, # ] && ! KeyExistsQ[ inFinal, # ] & ],
        "Moved"   -> moved,
        "New"     -> new,
        "Runs"    -> runs
    |>
];

inPlaceSets // endDefinition;


(* The writes that show the sets of inPlaceSets in the notebook, from the cells of the notebook (nCells) and of the
   snapshot (sCells) that they need, by their ExpressionUUIDs. A cell of the notebook that shows a change has its
   original: the old cell of its CellDiff payload, or none for a cell that shows an insertion (originalCell). The
   snapshot's cell is the model's (liveCell), and they are shown as CellDiff shows the cells of a comparison:
     changed  the cell, its original paired with it (pairedCells: a cell that only shows changes, or a deletion and an
              insertion if no editor shows the change), or an insertion if it has no original
     deleted  a deletion of its original, which keeps the ExpressionUUID; a cell without original goes
     moved    the same at the old place, but with a new ExpressionUUID, and an insertion at the new place
     new      an insertion
   A cell that reads as its original again (the model undid its change) is written without a change. Gives:
     "Insert"   { anchor, side, cells } for each run
     "Replace"  { uuid, cells } for the cells written in their places
     "Delete"   the ExpressionUUIDs of the cells deleted
     "Order"    the ExpressionUUIDs of the notebook's cells afterwards
     "Written"  those of the cells that the writes replace or delete
     "Shown"    ExpressionUUID -> <| "Kind" -> "Changed" | "Inserted" | "Deleted", "Cell" -> the cell written, "Of" ->
                the ExpressionUUID of the model's cell |> for the cells written that show a change *)
inPlaceWrites // beginDefinition;

inPlaceWrites[ current_List, sets_Association, nCells_Association, sCells_Association ] := Module[
    { paired, inserted, deleted, replace, delete, insert, of, shown, written, before, after, self },
    { paired, inserted, deleted } = cellDiff /@ { "pairedCells", "insertedCell", "deletedCell" };
    replace = <| |>;
    delete  = { };
    (* changed cells: the first cell that pairing gives is the deletion of a pair, which gets a new ExpressionUUID *)
    Do[
        With[ { live = liveCell @ sCells @ uuid, original = originalCell @ nCells @ uuid },
            Replace[
                If[ original === None, { inserted @ live }, Flatten @ { paired[ original, live ] } ],
                {
                    { cell_Cell } /; stableCell @ cell === stableCell @ nCells @ uuid :> Null,
                    { cell_ } :> (replace[ uuid ] = { withUUID[ shownCell @ cell, uuid ] }),
                    { old_, new_ } :> (replace[ uuid ] = { withUUID[ shownCell @ old, CreateUUID[ ] ], withUUID[ shownCell @ new, uuid ] })
                }
            ]
        ],
        { uuid, sets[ "Changed" ] }
    ];
    Do[
        With[ { original = originalCell @ nCells @ uuid },
            If[ original === None,
                AppendTo[ delete, uuid ],
                replace[ uuid ] = { withUUID[ shownCell @ deleted @ original, If[ MemberQ[ sets[ "Moved" ], uuid ], CreateUUID[ ], uuid ] ] }
            ]
        ],
        { uuid, Join[ sets[ "Deleted" ], sets[ "Moved" ] ] }
    ];
    insert = Function[ run, { run[[ 1 ]], run[[ 2 ]], withUUID[ shownCell @ inserted @ liveCell @ sCells @ #, # ] & /@ run[[ 3 ]] } ] /@ sets[ "Runs" ];
    (* the order afterwards: each cell of the notebook as what it is written as, with the runs before and after it *)
    { before, after } = Association @ Cases[ insert, { anchor_String, #, cells_ } :> anchor -> cellUUID /@ cells ] & /@ { "Before", "After" };
    self    = Join[ AssociationThread[ current -> List /@ current ], Map[ cellUUID, replace, { 2 } ], AssociationMap[ { } &, delete ] ];
    written = Join[ Keys @ replace, delete ];
    (* a cell written in the place of another shows the change of that one; a new cell its own: *)
    of      = Association @ KeyValueMap[ Thread[ cellUUID /@ #2 -> #1 ] &, replace ];
    shown   = Association @ Cases[
        Join[ Flatten @ Values @ replace, Flatten @ insert[[ All, 3 ]] ],
        cell: Cell[ ___, CellTags -> tags_, ___ ] /; MemberQ[ Flatten @ { tags }, $diffTag ] :> cellUUID @ cell -> <|
            "Kind" -> Which[ MemberQ[ Flatten @ { tags }, $insertedTag ], "Inserted", MemberQ[ Flatten @ { tags }, $deletedTag ], "Deleted", True, "Changed" ],
            "Cell" -> cell,
            "Of"   -> Lookup[ of, cellUUID @ cell, cellUUID @ cell ]
        |>
    ];
    <|
        "Insert"  -> insert,
        "Replace" -> KeyValueMap[ List, replace ],
        "Delete"  -> delete,
        "Order"   -> Join[
            Flatten @ Cases[ insert, { None, _, cells_ } :> cellUUID /@ cells ],
            Flatten[ Join[ Lookup[ before, #, { } ], self @ #, Lookup[ after, #, { } ] ] & /@ current ]
        ],
        "Written" -> written,
        "Shown"   -> shown
    |>
];

inPlaceWrites // endDefinition;


(* What a cell of the notebook shows the change of: its original (rejecting it gives that), or None for a cell that
   shows an insertion *)
originalCell // beginDefinition;
originalCell[ cell_Cell ] := If[ MemberQ[ cellTags @ cell, $insertedTag ], None, cellDiff[ "$rejectedCell" ][ cell ] ];
originalCell // endDefinition;


(* The model's cell of the snapshot, without what shows a change (accepting it gives that) *)
liveCell // beginDefinition;
liveCell[ cell_Cell ] := cellDiff[ "$acceptedCell" ][ cell ];
liveCell // endDefinition;


cellTags // beginDefinition;
cellTags[ cell_Cell ] := Flatten @ Cases[ cell, (CellTags -> tags_) :> tags, { 1 } ];
cellTags // endDefinition;


(* A cell that pairing gives as CellDiff writes it: an inert host[ new, old, tags ] as a cell that shows the change
   line by line *)
shownCell // beginDefinition;

shownCell[ cell_ ] := Replace[
    cell,
    cellDiff[ "host" ][ new_, old_, tags___ ] :> cellDiff[ "taggedCell" ][ cellDiff[ "hostCell" ][ new, old, "Lines" ], tags ]
];

shownCell // endDefinition;


(* A cell without what changes when it is saved or written (ExpressionUUID, CellChangeTimes and CellLabel), as CellDiff
   compares cells *)
stableCell // beginDefinition;
stableCell[ cell_Cell ] := cellDiff[ "stableCell" ][ cell ];
stableCell // endDefinition;


(* A function of CellDiff's notebook comparison by its name, which can be private: the cells that it writes, and how
   it resolves them, are used as they are *)
cellDiff // beginDefinition;

cellDiff[ name: "CellDiffStyleDefinitions"|"CellDiffToolbarButton"|"CellDiffToolbarGroup" ] :=
    (notebookDiffFunction[ ]; Symbol[ "CellDiffControlStyles`" <> name ]);
cellDiff[ name_String ] := (notebookDiffFunction[ ]; Symbol[ "CellDiffNotebookDiff`Private`" <> name ]);

cellDiff // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*finishShownDiff*)

(* When the turn ends: a notebook that the turn showed changes in gets CellDiff's toolbar if it still shows some, whose
   Accept All and Reject All give it its own options back, and which its dynamic expression attaches again when the
   notebook is opened again (as CellDiff's show does). If the user resolved them all already, it gets its own
   options back now, as Accept All gives them (also the dynamic expression, which may still have the toolbar of an
   earlier comparison). options are the notebook's own options, or None if the turn showed no change in it.
   The toolbar that is attached has the menu of approvalMenu too. The one that the dynamic expression attaches when the
   notebook is opened again doesn't, so that it needs no Chatbook, as CellDiff's own. If the notebook's edits are
   approved, Accept All is pressed, which runs when the turn has ended. *)
finishShownDiff // beginDefinition;

finishShownDiff[ _NotebookObject, None ] := Null;

finishShownDiff[ nb_NotebookObject, options_List ] := With[ { restore = cellDiff[ "restoreOptions" ][ options ] },
    If[ Cells[ nb, CellTags -> $diffTag ] === { },
        SetOptions[ nb, restore ],
        With[ { toolbar = cellDiff[ "diffToolbar" ][ restore, False ] },
            (* first, since setting the dynamic expression can evaluate it, which attaches its own toolbar: *)
            cellDiff[ "$attachToolbar" ][ nb, withApprovalMenu[ toolbar, nb ] ];
            SetOptions[ nb, Select[ cellDiff[ "diffOptions" ][ restore, toolbar ], MatchQ[ NotebookDynamicExpression -> _ ] ] ];
            If[ autoApplyEditsQ @ nb,
                Replace[
                    Cells[ nb, AttachedCell -> True, CellTags -> $toolbarTag ],
                    { cell_CellObject, ___ } :> pressButton[ nb, cell, $diffTag <> "AcceptAll" ]
                ]
            ]
        ]
    ]
];

finishShownDiff // endDefinition;


(* CellDiff's toolbar with approvalMenu after its buttons, in a frame of its own as they are. A toolbar of another form
   stays as it is. *)
withApprovalMenu // beginDefinition;

withApprovalMenu[ toolbar_Cell, nb_NotebookObject ] := Replace[
    toolbar,
    Cell[ BoxData @ FrameBox[ GridBox[ { row_List }, grid___ ], frame___ ], cell___ ] :> Cell[
        BoxData @ FrameBox[
            GridBox[ { Append[ row, cellDiff[ "CellDiffToolbarGroup" ][ ToBoxes @ approvalMenu[ nb, toolbarMenuLabel ] ] ] }, grid ],
            frame
        ],
        cell
    ]
];

withApprovalMenu // endDefinition;


(* The label of the toolbar's menu: the frame of a button of CellDiff's toolbar, without the button, with the size and
   color of the text of its buttons. The text is in a grid as theirs is (labeledGlyph), which puts it on their baseline:
   a plain string sits a pixel lower. *)
toolbarMenuLabel // beginDefinition;

toolbarMenuLabel[ content_ ] := RawBoxes @ First @ cellDiff[ "CellDiffToolbarButton" ][
    GridBox[
        { { ToBoxes @ Style[ content, FontSize -> 12, FontColor -> cellDiff[ "$toolbarInk" ] ] } },
        GridBoxAlignment -> { "Columns" -> { { Center } }, "Rows" -> { { Center } } },
        GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
    ],
    Automatic,
    Automatic
];

toolbarMenuLabel // endDefinition;


(* The files in Assets/CellDiff (CellDiffNotebookDiff.wl, which loads CellDiffControlStyles.wl from its own directory)
   are copied from the FE repository's docs/CellDiff (as of its commit cb4e2cdb163) until the front end ships
   the comparison; keep them in sync. The copy has one change that the FE repository does not have yet, and that a new
   copy must not drop: cells that are not deletable are made deletable before they are written over (unlockPacket in
   CellDiffNotebookDiff.wl). The edits of an open notebook are written with private functions of
   CellDiffNotebookDiff.wl, by their names (cellDiff), which a new copy must still have. They are loaded once per
   session, when edits are first shown, with their contexts kept off $ContextPath; the function is kept only once it
   is defined. *)
notebookDiffFunction // beginDefinition;

notebookDiffFunction[ ] := Module[ { file },
    file = FileNameJoin @ { $thisPaclet[ "AssetLocation", "CellDiff" ], "CellDiffNotebookDiff.wl" };
    If[ ! FileExistsQ @ file, toolError[ "The notebook comparison was not found." ] ];
    Quiet @ Block[ { $ContextPath = $ContextPath }, Get @ file ];
    If[ Names @ $notebookDiffFunction === { },
        toolError[ "The notebook comparison could not be loaded." ]
    ];
    notebookDiffFunction[ ] = Symbol @ $notebookDiffFunction
];

notebookDiffFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebooks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Notebook ids*)

(* The id of a notebook: the start of the UUID of its window, the second element of its NotebookObject, which no other
   window has. The first element is the ExpressionUUID that the file has, and copies of a file share it (so do the
   notebooks that Export writes in one session). Known edge case: the id changes when the notebook is closed and opened
   again, reverted, or the front end restarts (Save As keeps it), so an id from an earlier turn can name nothing. *)
notebookID // beginDefinition;
notebookID[ NotebookObject[ _String, uuid_String, ___ ] ] := ToLowerCase @ StringTake[ uuid, UpTo @ $idLength ];
notebookID[ nbo_NotebookObject ] := IntegerString[ Hash @ nbo, 16 ];
notebookID // endDefinition;


(* The first UUID of a NotebookObject in lower case, or None. The notebook context shows the NotebookObject, and models
   give this UUID as notebook (GH#2070). It names a notebook as long as no other listed notebook shares it (see
   notebookID). *)
notebookUUID // beginDefinition;
notebookUUID[ NotebookObject[ uuid_String, ___ ] ] := ToLowerCase @ uuid;
notebookUUID[ _ ] := None;
notebookUUID // endDefinition;


(* A NotebookObject that the model gives as text, as the notebook context shows it (NotebookObject["uuid1", "uuid2"]),
   as its second UUID, which names the notebook's window, or as its only one. Any other name stays as it is. *)
nameFromObject // beginDefinition;

nameFromObject[ spec_String ] /; StringStartsQ[ spec, "NotebookObject[" ] := Replace[
    StringCases[ spec, "\"" ~~ uuid: Except[ "\"" ].. ~~ "\"" :> uuid ],
    { { _, uuid_, ___ } | { uuid_ } :> uuid, _ -> spec }
];

nameFromObject[ spec_String ] := spec;

nameFromObject // endDefinition;


(* A name as the model may give it: without white space and quotes around it *)
cleanName // beginDefinition;
cleanName[ s_String ] := StringTrim[ s, (WhitespaceCharacter | "\"" | "'" | "`").. ];
cleanName // endDefinition;


(* An id as the model may give it: a clean name in lower case (UUIDs are) *)
cleanID // beginDefinition;
cleanID[ s_String ] := ToLowerCase @ cleanName @ s;
cleanID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*listedNotebooks*)

(* The notebooks that the tools can reach, front to back, each as <| "NotebookObject", "ID", "Title", "File",
   "Modified" |> ("Title" and "File" are None if not known): the "Included" notebooks of
   SourceNotebookObjectInformation[ ], without help pages, the Messages window and deployed notebooks. A notebook that
   the user excluded from chats is not "Included". *)
listedNotebooks // beginDefinition;

listedNotebooks[ ] := If[ $FrontEnd === Null, { }, Enclose[
    Module[ { messages, info, deployed },
        messages = MessagesNotebook[ ];
        info = Select[
            ConfirmMatch[ SourceNotebookObjectInformation[ ], { ___Association }, "Information" ],
            TrueQ @ #[ "Included" ] && #[ "DocumentType" ] =!= "Help" && #[ "NotebookObject" ] =!= messages &
        ];
        deployed = If[ info === { }, { }, AbsoluteCurrentValue[ Lookup[ info, "NotebookObject" ], Deployed ] ];
        ConfirmAssert[ ListQ @ deployed && Length @ deployed === Length @ info, "Deployed" ];
        notebookEntry /@ Pick[ info, TrueQ /@ deployed, False ]
    ],
    throwInternalFailure
] ];

listedNotebooks // endDefinition;


notebookEntry // beginDefinition;

notebookEntry[ info_Association ] := <|
    "NotebookObject" -> info[ "NotebookObject" ],
    "ID"             -> notebookID @ info[ "NotebookObject" ],
    "Title"          -> Replace[ Lookup[ info, "WindowTitle", None ], Except[ _String ] -> None ],
    "File"           -> Replace[ Lookup[ info, "FileName", None ], Except[ _String ] -> None ],
    "Modified"       -> TrueQ @ Lookup[ info, "ModifiedInMemory", False ]
|>;

notebookEntry // endDefinition;


(* Whether a file is open in a notebook that the user excluded from chats: one that
   SourceNotebookObjectInformation[ ] gives without "Included", which that setting alone does. It is not listed, so
   without this test its file would be opened as any other file. *)
excludedFileQ // beginDefinition;

excludedFileQ[ file_String ] := AnyTrue[
    SourceNotebookObjectInformation[ ],
    ! TrueQ @ #[ "Included" ] && sameFileQ[ Lookup[ #, "FileName", None ], file ] &
];

excludedFileQ // endDefinition;

$excludedNotebookText = "`1` is a notebook that the user excluded from AI chats, so it is not read or edited.";


(* The notebook that the chat's notebook context is taken from (what NotebookReader reads), or None *)
userNotebook // beginDefinition;

userNotebook[ ] := Replace[
    catchQuiet @ contextNotebook @ Replace[ $ChatHandlerData[ "ChatNotebookSettings" ], Except[ _Association ] -> <| |> ],
    { { nbo_NotebookObject, _ } :> nbo, _ -> None }
];

userNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*openSource*)

(* What a snapshot is made of: <| "Source" -> a listed NotebookObject, a .nb file or None, "SourceID", "Title" |>, or
   None if nothing has the name (a clean one, see resolveNotebook). A listed notebook is named by its id (or a start of
   it, or the whole UUID of its window, see notebookID), else by the whole first UUID of its NotebookObject
   (notebookUUID), else by its window title, else by its file. Its NotebookObject as text names it by a UUID in it
   (nameFromObject). Only a name that is none of these is looked for on the disk. *)
openSource // beginDefinition;

openSource[ _Missing ] := <| "Source" -> None, "SourceID" -> None, "Title" -> "Untitled" |>;

openSource[ spec_String ] := Module[ { entries, id, matches, file },
    entries = listedNotebooks[ ];
    id      = ToLowerCase @ nameFromObject @ spec;
    matches = If[ StringLength @ id >= $minPrefixLength,
        Select[ entries, StringStartsQ[ #[ "ID" ], id ] || StringStartsQ[ id, #[ "ID" ] ] & ],
        { }
    ];
    If[ matches === { }, matches = Select[ entries, notebookUUID @ #[ "NotebookObject" ] === id & ] ];
    If[ matches === { }, matches = Select[ entries, #[ "Title" ] === spec & ] ];
    If[ matches === { }, matches = Select[ entries, sameFileQ[ #[ "File" ], spec ] & ] ];
    file = If[ matches === { }, notebookFile @ spec, None ];
    Which[
        Length @ matches === 1,
            entrySource @ First @ matches,
        Length @ matches > 1,
            toolError[
                "`1` matches more than one notebook: `2`. Give its id, its title or its file.",
                quoted @ spec,
                StringRiffle[ #[ "ID" ] <> " (" <> quoted @ inlineText @ Replace[ #[ "Title" ], None -> "Untitled" ] <> ")" & /@ matches, ", " ]
            ],
        StringQ @ file && excludedFileQ @ file,
            toolError[ $excludedNotebookText, quoted @ spec ],
        StringQ @ file,
            <| "Source" -> file, "SourceID" -> None, "Title" -> FileNameTake @ file |>,
        True,
            None
    ]
];

openSource // endDefinition;


entrySource // beginDefinition;

entrySource[ entry_Association ] := <|
    "Source"   -> entry[ "NotebookObject" ],
    "SourceID" -> entry[ "ID" ],
    "Title"    -> Replace[ entry[ "Title" ], None :> Replace[ entry[ "File" ], { f_String :> FileNameTake @ f, _ -> "Untitled" } ] ]
|>;

entrySource // endDefinition;


(* A .nb file that exists, as the expanded name that it was given by, or None. That name is what a snapshot is made
   from and what is opened to show its edits. *)
notebookFile // beginDefinition;

notebookFile[ spec_String ] := With[ { file = Quiet @ ExpandFileName @ spec },
    If[ StringQ @ file && ToLowerCase @ FileExtension @ file === "nb" && FileExistsQ @ file && ! DirectoryQ @ file,
        file,
        None
    ]
];

notebookFile // endDefinition;


(* Whether two names are one file, as far as their text says (normalFileName). This is a best effort and no boundary:
   another name that the file system resolves to the file is another file here (a short name, a junction or a link,
   a UNC name, another drive letter, a \\?\ prefix, a hard link), so a notebook that the user excluded from chats can
   be opened as a file by such a name. Known edge case: on a macOS volume that tells letter cases apart, two files
   whose names only differ in case are taken for one. *)
sameFileQ // beginDefinition;
sameFileQ[ file_String, spec_String ] := MatchQ[ normalFileName /@ { file, spec }, { name_String, name_String } ];
sameFileQ[ _, _ ] := False;
sameFileQ // endDefinition;


(* The name that a file is compared by, or None: expanded, with forward slashes, and in lower case where the file
   system has no letter case ($ignoreFileCase). This is text only: nothing is asked of the disk or the network, so a
   name on a share that can't be reached costs nothing. *)
normalFileName // beginDefinition;

normalFileName[ file_String ] := Replace[
    Quiet @ ExpandFileName @ file,
    { name_String :> If[ TrueQ @ $ignoreFileCase, ToLowerCase, Identity ][ StringReplace[ name, "\\" -> "/" ] ], _ -> None }
];

normalFileName // endDefinition;


(* A title or file name in a result or an error: on one line *)
inlineText // beginDefinition;
inlineText[ text_String ] := StringReplace[ text, ("\r\n"|"\n"|"\r") -> " " ];
inlineText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Snapshots*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookRecord*)

(* What a tool works with: a notebook that is read or written under a name.
     "Name"      the handle of a snapshot (s1, s2, ..., or the notebook's id for a snapshot of an open notebook), which
                 $snapshots has the record under, or the id of an open notebook that is read as it is
     "Notebook"  the NotebookObject that is read and written: the snapshot, or the open notebook itself
     "Source", "SourceID", "Title"  what it was made of (openSource)
     "Table"     the notebook whose table has the ids of its cells
     "Edits"     None, or once a snapshot is edited the ExpressionUUIDs of the cells that a call changed (what they are
                 used for to show the edits: see showNotebookDiff and inPlaceSets)
     "Deleted"   the ids of the cells that WriteCells calls deleted from a snapshot
     "Chat"      the ConversationUUID of the chat that made it, or None
     "Start"     only for a snapshot of an open notebook: the ExpressionUUIDs of its cells when it was made (newSnapshot),
                 so that the cells that the user adds to the notebook meanwhile are not taken for deleted ones
     "Fresh"     True only in the copy that withSnapshot gives to the call that made the snapshot (see notebookName) *)
notebookRecord // beginDefinition;

notebookRecord[ name_String, nbo_NotebookObject, source_Association ] := <|
    "Name"     -> name,
    "Notebook" -> nbo,
    source,
    "Table"    -> Replace[ source[ "Source" ], Except[ _NotebookObject ] -> nbo ],
    "Edits"    -> None,
    "Deleted"  -> { },
    "Chat"     -> currentChat[ ]
|>;

notebookRecord // endDefinition;


(* What a result or an error calls the notebook of a record: its name and its title *)
notebookLabel // beginDefinition;
notebookLabel[ record_Association ] := notebookName @ record <> " (" <> quoted @ inlineText @ record[ "Title" ] <> ")";
notebookLabel // endDefinition;


(* The name of the notebook of a record that the model can give as notebook: its "Name". The call that made a snapshot
   only reports its handle if it writes something, and else closes the snapshot (withSnapshot), so its errors name
   the source: the id of the open notebook, or the file in quotes, not shortened *)
notebookName // beginDefinition;

notebookName[ record_Association ] := Which[
    ! TrueQ @ record[ "Fresh" ], record[ "Name" ],
    StringQ @ record[ "SourceID" ], record[ "SourceID" ],
    True, "\"" <> record[ "Source" ] <> "\""
];

notebookName // endDefinition;


snapshotLabels // beginDefinition;
snapshotLabels[ snapshots_Association ] := StringRiffle[ notebookLabel /@ Values @ snapshots, ", " ];
snapshotLabels // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*chatSnapshots*)

(* A snapshot belongs to the chat that opened it (its ConversationUUID; None outside such a chat): a snapshot that an
   earlier chat left open (its edits could not be shown, or it was opened only to read a file) is stale for a later
   one, since the user may have changed the notebook since. The tools only see the snapshots of the running chat; newSnapshot discards a
   stale snapshot of the same notebook, and one of another chat when too many are open.
   A snapshot of an open notebook is only kept while it has edits (withSnapshot), so nothing is read from a snapshot
   that could as well be read from the notebook.
   Known limitation: a snapshot whose edits could not be shown (showEdits, other than one of a file that is gone) is
   read and edited again in later turns of the chat as it is, also when the user changed the notebook since, and is the
   target of calls without notebook if it is the chat's only snapshot. *)
chatSnapshots // beginDefinition;
chatSnapshots[ ] := With[ { chat = currentChat[ ] }, Select[ $snapshots, #[ "Chat" ] === chat & ] ];
chatSnapshots // endDefinition;


(* The running chat's settings are in $ChatHandlerData during a tool call ($currentChatSettings is not: catchTop resets
   it when the tool function is called outside of the chat's own evaluation) *)
currentChat // beginDefinition;

currentChat[ ] := Replace[
    $ChatHandlerData,
    { KeyValuePattern[ "ChatNotebookSettings" -> KeyValuePattern[ "ConversationUUID" -> id_String ] ] :> id, _ -> None }
];

currentChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveNotebook*)

(* What a tool works on: the handle of one of the chat's snapshots, or (if any is True) the source of a notebook that
   the chat has no snapshot of, as openSource gives it. Without the notebook argument it is the chat's only snapshot,
   else the open notebook that the chat's turn edited (editedNotebooks: a snapshot of an open notebook only lasts for
   one call), and else the notebook the user is working in. Several of the first two are an error. A handle that is
   not open in a chat without snapshots is taken the same way: models guess s1. Anything else that is not a handle is a
   notebook as OpenNotebook takes it. The argument is cleaned once (cleanName), so that it is one name for handles,
   ids, titles and files: a listed notebook that is named by its file in quotes is that notebook, and not the file on
   the disk. *)
resolveNotebook // beginDefinition;

resolveNotebook[ argument_, any: True | False ] := Module[ { spec, snapshots, name, default, edited, user, source },
    requireFrontEnd[ ];
    spec      = Replace[ argument, s_String :> cleanName @ s ];
    snapshots = chatSnapshots[ ];
    name      = If[ StringQ @ spec, ToLowerCase @ spec, None ];
    default   = name === None || (snapshots === <| |> && StringMatchQ[ name, "s" ~~ DigitCharacter.. ]);
    edited    = If[ any && default, editedNotebooks[ ], { } ];
    Which[
        KeyExistsQ[ snapshots, name ],
            name,
        default && Length @ snapshots > 1,
            toolError[ "Several snapshots are open: `1`. Give one of them as notebook.", snapshotLabels @ snapshots ],
        default && Length @ snapshots + Length @ edited > 1,
            toolError[
                "Several notebooks could be meant: `1`. Give one of them as notebook.",
                StringRiffle[ Join[ notebookLabel /@ Values @ snapshots, #[ "SourceID" ] <> " (" <> quoted @ inlineText @ #[ "Title" ] <> ")" & /@ edited ], ", " ]
            ],
        default && Length @ snapshots === 1,
            First @ Keys @ snapshots,
        ! any && snapshots === <| |>,
            toolError[ "No snapshot is open." ],
        ! any,
            toolError[ "`1`.", notOpenText[ spec, snapshots ] ],
        edited =!= { },
            First @ edited,
        True,
            source = If[ default,
                user = userNotebook[ ];
                Replace[
                    SelectFirst[ listedNotebooks[ ], #[ "NotebookObject" ] === user &, None ],
                    {
                        entry_Association :> entrySource @ entry,
                        _ :> toolError[ "The notebook the user is working in was not found. OpenNotebook opens a notebook that ListNotebooks lists." ]
                    }
                ],
                Replace[
                    openSource @ spec,
                    None :> toolError[ "`1`, and no open notebook or .nb file matches it.", notOpenText[ spec, snapshots ] ]
                ]
            ];
            First[ Keys @ Select[ snapshots, sameSourceQ[ #[ "Source" ], source[ "Source" ] ] & ], source ]
    ]
];

resolveNotebook // endDefinition;


(* The open notebooks that the chat's turn showed edits in ($shownDiffs) and that are still listed, as sources
   (entrySource). The snapshot of an open notebook is closed after its call, so without this a later call of the turn
   that leaves out notebook would go to the user's notebook, with the cell ids of the other one. *)
editedNotebooks // beginDefinition;

editedNotebooks[ ] := With[ { notebooks = Cases[ Keys @ $shownDiffs, { currentChat[ ], nbo_ } :> nbo ] },
    If[ notebooks === { }, { }, entrySource /@ Select[ listedNotebooks[ ], MemberQ[ notebooks, #[ "NotebookObject" ] ] & ] ]
];

editedNotebooks // endDefinition;


notOpenText // beginDefinition;

notOpenText[ spec_, snapshots_Association ] := StringJoin[
    quoted @ spec, " is not an open snapshot",
    If[ snapshots === <| |>, "", " (open: " <> snapshotLabels @ snapshots <> ")" ]
];

notOpenText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*newSnapshot*)
(* Whether two sources are the same notebook. Notebooks are compared by their window, the second element of the
   NotebookObject, as notebookID does: Save As changes the first element and keeps the window. *)
sameSourceQ // beginDefinition;
sameSourceQ[ NotebookObject[ _String, window_String, ___ ], NotebookObject[ _String, window_String, ___ ] ] := True;
sameSourceQ[ a_NotebookObject, b_NotebookObject ] := a === b;
sameSourceQ[ a_String, b_String ] := sameFileQ[ a, b ];
sameSourceQ[ _, _ ] := False;
sameSourceQ // endDefinition;


(* Has the front end make a snapshot of a source that the chat has none of, and gives its record, which $snapshots
   has under a new handle; at most $maxSnapshots are open. A snapshot of the same notebook that an earlier chat left
   open is stale (chatSnapshots): it is discarded. The ids of the snapshot's cells are those of its source, whose
   cells have the same ExpressionUUIDs (withCellTable).
   The handle of a snapshot of an open notebook is the notebook's id: its edits are shown in the notebook right after
   the call (showToolCallEdits), which closes it, so the next call makes another one. The model knows the notebook by
   one name that way. *)
newSnapshot // beginDefinition;

newSnapshot[ source_Association ] := Module[ { stale, nbo, handle },
    Scan[ closeSnapshot, Keys @ Select[ $snapshots, sameSourceQ[ #[ "Source" ], source[ "Source" ] ] & ] ];
    If[ Length @ $snapshots >= $maxSnapshots,
        (* the oldest snapshot of an earlier chat makes room (chatSnapshots), else this chat has too many open *)
        stale = First[ Keys @ Select[ $snapshots, #[ "Chat" ] =!= currentChat[ ] & ], None ];
        If[ StringQ @ stale,
            closeSnapshot @ stale,
            toolError[
                "`1` snapshots are open already, the most there can be: `2`. Close one with CloseNotebook before \
opening another.",
                Length @ $snapshots,
                snapshotLabels @ $snapshots
            ]
        ]
    ];
    nbo = notebookFrontEnd[ "Snapshot", source[ "Source" ] ];
    If[ ! MatchQ[ nbo, _NotebookObject ],
        toolError[ "The front end could not make a snapshot of `1`.", quoted @ source[ "Title" ] ]
    ];
    (* A file that is not open can say itself that it is excluded from chats: *)
    If[ StringQ @ source[ "Source" ] && TrueQ @ notebookFrontEnd[ "Excluded", nbo ],
        notebookFrontEnd[ "Close", nbo ];
        toolError[ $excludedNotebookText, quoted @ source[ "Title" ] ]
    ];
    handle = If[ MatchQ[ source[ "Source" ], _NotebookObject ], source[ "SourceID" ], "s" <> ToString[ ++$snapshotCount ] ];
    $snapshots[ handle ] = Join[
        notebookRecord[ handle, nbo, source ],
        If[ MatchQ[ source[ "Source" ], _NotebookObject ],
            <| "Start" -> Cases[ notebookFrontEnd[ "Cells", nbo ], CellObject[ uuid_String, ___ ] :> uuid ] |>,
            <| |>
        ]
    ]
];

newSnapshot // endDefinition;


closeSnapshot // beginDefinition;

closeSnapshot[ handle_String ] := (
    notebookFrontEnd[ "Close", $snapshots[ handle, "Notebook" ] ];
    KeyDropFrom[ $snapshots, handle ];
);

closeSnapshot // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withNotebook*)

(* The text that a reading tool gives for its notebook argument: what function gives for the record of what is read.
   That is the chat's snapshot of the notebook if it has one, which has the chat's edits. An open notebook without a
   snapshot is read as it is, under its id. A file that is not open has to be opened as a snapshot, which the result
   says. *)
withNotebook // beginDefinition;

withNotebook[ spec_, function_ ] := With[ { target = resolveNotebook[ spec, True ] },
    Which[
        StringQ @ target,
            withRecord[ $snapshots @ target, function ],
        MatchQ[ target[ "Source" ], _NotebookObject ],
            reportUserChanges[ target[ "Source" ], target[ "SourceID" ] ];
            withRecord[ notebookRecord[ target[ "SourceID" ], target[ "Source" ], target ], function ],
        True,
            With[ { opened = newSnapshot @ target },
                $openedText[ notebookLabel @ opened ] <> withRecord[ opened, function ]
            ]
    ]
];

withNotebook // endDefinition;

$openedText = StringTemplate[ "Opened `1`, a snapshot of the notebook.\n\n" ];


(* What function gives for a record, with the ids and the originals of its cells in place *)
withRecord // beginDefinition;

withRecord[ record_Association, function_ ] :=
    withCellTable[ { record[ "Table" ], record[ "Notebook" ] }, function @ record ];

withRecord // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withSnapshot*)

(* The text that an editing tool gives for its notebook argument: what function gives for the record of the snapshot
   that it edits. That is the chat's snapshot of the notebook if it has one. Else a snapshot is made now, so that it
   is the notebook as the user has it at the first edit, and the result says that it was opened. If the call then
   edits nothing (it fails, or it changes nothing), the snapshot is closed again and its handle is free: the next
   edit starts from the notebook as it is then. So the record that this call gets has "Fresh", and its errors name the
   source and not the handle (notebookName).
   A failed edit costs a snapshot this way. Converting the text before the snapshot is made would avoid that.
   A snapshot of an open notebook has the notebook's id as its handle (newSnapshot), so the result doesn't say that it
   was opened. The notebook can show changes of earlier calls, which the snapshot has as the model made them (the
   model is told what the user did with them, see reportUserChanges). *)
withSnapshot // beginDefinition;

withSnapshot[ spec_, function_ ] := With[ { target = resolveNotebook[ spec, True ] },
    If[ StringQ @ target,
        withRecord[ $snapshots @ target, function ],
        With[ { open = MatchQ[ target[ "Source" ], _NotebookObject ] },
            If[ open, reportUserChanges[ target[ "Source" ], target[ "SourceID" ] ] ];
            With[ { opened = newSnapshot @ target },
                With[ { handle = opened[ "Name" ] },
                    WithCleanup[
                        With[ { text = withRecord[ Append[ opened, "Fresh" -> True ], function ] },
                            If[ open || $snapshots[ handle, "Edits" ] === None, text, $openedText[ notebookLabel @ opened ] <> text ]
                        ],
                        If[ $snapshots[ handle, "Edits" ] === None, closeSnapshot @ handle; If[ ! open, $snapshotCount-- ] ]
                    ]
                ]
            ]
        ]
    ]
];

withSnapshot // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cells*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withNotebookCellSyntax*)

(* Evaluates eval so that CellToString writes the cells of a notebook in the cell syntax as the tools read them in the
   running chat: with the ids of the notebook's table, and with what it records for them kept there. The notebook
   context calls this for the user's notebook, so that a cell has the same id and reads the same there and in a
   snapshot of the notebook. *)
withNotebookCellSyntax // beginDefinition;
withNotebookCellSyntax // Attributes = { HoldRest };
withNotebookCellSyntax[ nbo_NotebookObject, eval_ ] :=
    withCellTable[ { nbo, nbo }, Block[ { $includeCellXML = True, $preserveCellBoxes = Automatic }, eval ] ];

withNotebookCellSyntax // endDefinition;


(* Evaluates eval with the ids and the originals of a table. table is the notebook that the table belongs to. If the
   chat has not seen it yet, the cells of nb (the notebook, or a snapshot of it) are numbered c1, c2, ... in their
   order. A cell that is seen later gets the next number, so an id stays with its cell (its ExpressionUUID) for the
   life of the table. The tools give CellToString its options themselves, so that the cell syntax is not on for what
   else they call (the evaluator, the chat formatter). What eval gives is what the model gets (the notebook context, a
   result of NotebookReader or of a tool): the cells that it shows whole are recorded as seen. *)
withCellTable // beginDefinition;
withCellTable // Attributes = { HoldRest };

withCellTable[ { table_NotebookObject, nb_NotebookObject }, eval_ ] := With[ { key = { currentChat[ ], table } },
    If[ ! KeyExistsQ[ $cellTables, key ], newCellTable[ key, nb ] ];
    Block[
        {
            $tableKey           = key,
            $cellIDFunction     = cellID[ key, # ] &,
            $cellOriginals      = $cellTables[ key, "Originals" ],
            $structuredNotebook = $cellTables[ key, "Structure" ]
        },
        WithCleanup[
            With[ { result = eval }, If[ $recordSeenCells, seeCells @ wholeCells @ result ]; result ],
            $cellTables = Append[ KeyDrop[ $cellTables, Key @ key ], key -> <| $cellTables @ key, "Originals" -> $cellOriginals |> ]
        ]
    ]
];

withCellTable // endDefinition;


(* The ids of the cells whose whole body a result gives the model: those of its cell tags that do not say truncated
   (an outline line and a search line are no tags). *)
wholeCells // beginDefinition;
wholeCells[ text_String ] := StringCases[ text, $$wholeCellTag :> "$1" ];
wholeCells[ { text_String, ___ } ] := wholeCells @ text;
wholeCells[ _ ] := { };
wholeCells // endDefinition;

$$wholeCellTag = RegularExpression[ "(?m)^<cell id='(\\w+)'(?:(?! truncated='true'>$)[^\\n])*>$" ];


(* Records ids of the table in use as seen: WriteCells replaces the content of a cell only if the model has seen all
   of it *)
seeCells // beginDefinition;
seeCells[ { } ] := Null;
seeCells[ ids: { __String } ] := $cellTables[[ Key @ $tableKey, "Seen" ]] = Union[ $cellTables[ $tableKey, "Seen" ], ids ];
seeCells // endDefinition;


(* The oldest tables are dropped for a new one. The type is asked of the notebook that the table belongs to, since a copy
   does not have the tagging rules that tell it. *)
newCellTable // beginDefinition;

newCellTable[ key_List, nb_NotebookObject ] := With[
    { uuids = DeleteDuplicates @ Cases[ notebookFrontEnd[ "Cells", nb ], CellObject[ uuid_String, ___ ] :> uuid ] },
    $cellTables = Append[
        Take[ $cellTables, -Min[ Length @ $cellTables, $maxCellTables - 1 ] ],
        key -> <|
            "IDs"       -> AssociationThread[ uuids -> Map[ "c" <> ToString @ # &, Range @ Length @ uuids ] ],
            "Next"      -> Length @ uuids + 1,
            "Originals" -> <| |>,
            "Seen"      -> { },
            "Structure" -> structuredNotebook @ notebookFrontEnd[ "Type", Last @ key ]
        |>
    ]
];

newCellTable // endDefinition;


(* The id of a cell in a table (a new one for a cell that has none), or None for a cell without an ExpressionUUID *)
cellID // beginDefinition;

cellID[ key_List, uuid_String ] := Lookup[
    $cellTables[ key, "IDs" ],
    uuid,
    With[ { table = $cellTables @ key, id = "c" <> ToString @ $cellTables[ key, "Next" ] },
        $cellTables[ key ] = <| table, "IDs" -> Append[ table[ "IDs" ], uuid -> id ], "Next" -> table[ "Next" ] + 1 |>;
        id
    ]
];

cellID[ key_List, cell_ ] := Replace[ cellUUID @ cell, { uuid_String :> cellID[ key, uuid ], _ -> None } ];

cellID // endDefinition;


(* A cell that Chatbook reads has its CellObject as an option (notebookRead), and one that the tools write its
   ExpressionUUID *)
cellUUID // beginDefinition;
cellUUID[ CellObject[ uuid_String, ___ ] ] := uuid;
cellUUID[ Cell[ ___, CellObject -> CellObject[ uuid_String, ___ ], ___ ] ] := uuid;
cellUUID[ Cell[ ___, ExpressionUUID -> uuid_String, ___ ] ] := uuid;
cellUUID[ _ ] := None;
cellUUID // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookCells*)

(* The cells of the notebook of a record in their order, each as <| "ID", "UUID", "Object" |>: all of them, or the ones
   that have a style. A cell that only shows a deletion that the chat's turn made is not one of them
   (pendingDeletions). *)
notebookCells // beginDefinition;

notebookCells[ record_Association, style___ ] := Module[ { objects, hidden },
    objects = notebookFrontEnd[ "Cells", record[ "Notebook" ], style ];
    If[ ! MatchQ[ objects, { CellObject[ _String, ___ ]... } ],
        toolError[ "The front end could not list the cells of `1`.", notebookLabel @ record ]
    ];
    hidden = pendingDeletions @ record;
    If[ hidden =!= <| |>, objects = Select[ objects, ! KeyExistsQ[ hidden, First @ # ] & ] ];
    <| "ID" -> $cellIDFunction @ #, "UUID" -> First @ #, "Object" -> # |> & /@ objects
];

notebookCells // endDefinition;


(* The cells of a notebook as the model names them. In a structured notebook, each section that is one block (see
   $structuredNotebooks) is one of them, in the place of its header:
     <| "ID" -> its name, "UUID", "Object" -> those of its first cell, "Section" -> what structuredSections gives,
        "Cells" -> its item cells as notebookCells gives them |> *)
namedCells // beginDefinition;
namedCells[ record_Association ] := namedCells[ record, notebookCells @ record ];

namedCells[ record_Association, cells: { __ } ] /; AssociationQ @ $structuredNotebook := joinSections[
    cells,
    Replace[
        notebookFrontEnd[ "StylesAndTags", record[ "Notebook" ], cells[[ All, "Object" ]] ],
        { { styles_List, tags_List } :> structuredSections[ styles, tags ], _ -> { } }
    ],
    Function[ { section, header, items },
        With[ { id = section[ "ID" ], all = DeleteCases[ Prepend[ items, header ], None ] },
            (* The model has not seen all of a section to which the user added a cell (planSection names the model's own): *)
            If[ ! MatchQ[ Lookup[ $cellTables[ $tableKey, "IDs" ], all[[ All, "UUID" ]] ], { id.. } ],
                $cellTables[[ Key @ $tableKey, "Seen" ]] = DeleteCases[ $cellTables[ $tableKey, "Seen" ], id ]
            ];
            nameCells[ id, all[[ All, "UUID" ]] ];
            <| "ID" -> id, KeyTake[ First @ all, { "UUID", "Object" } ], "Section" -> section, "Cells" -> items |>
        ]
    ]
];

namedCells[ _, cells_List ] := cells;

namedCells // endDefinition;


sectionQ // beginDefinition;
sectionQ[ entry_Association ] := KeyExistsQ[ entry, "Section" ];
sectionQ // endDefinition;


(* The cells of an open notebook that belong to its sections, for the notebook context *)
sectionCells // beginDefinition;

sectionCells[ nbo_NotebookObject ] := DeleteDuplicates @ Flatten @ Map[
    { #[ "Object" ], #[[ "Cells", All, "Object" ]] } &,
    Select[ namedCells @ <| "Notebook" -> nbo, "Table" -> nbo |>, sectionQ ]
];

sectionCells // endDefinition;


(* Gives the cells of a section the name of its block as their id in the table in use, so that whatever tells the model
   about one of them (cells that are not shown, changes of the user) names the block. A cell that is not in the section
   any more gets another id when it is listed again. *)
nameCells // beginDefinition;

nameCells[ name_String, uuids: { __String } ] := $cellTables[[ Key @ $tableKey, "IDs" ]] = <|
    DeleteCases[ $cellTables[ $tableKey, "IDs" ], name ],
    Thread[ uuids -> name ]
|>;

nameCells // endDefinition;


(* The cells that only show a deletion in the open notebook of a record (or in its snapshot) that the chat's turn
   showed: ExpressionUUID -> that of the model's cell that was deleted. They are not the model's cells any more.
   Known gap: those of an earlier turn that the user has not resolved read as empty cells. *)
pendingDeletions // beginDefinition;

pendingDeletions[ record_Association ] := Replace[
    $shownDiffs[ { currentChat[ ], record[ "Table" ] }, "Cells" ],
    { cells_Association :> Select[ cells, #[ "Kind" ] === "Deleted" & ][[ All, "Of" ]], _ -> <| |> }
];

pendingDeletions // endDefinition;


(* The position of the cell that the model names: "c3", "#c3", "C3" or "3", or a section: "RelatedSymbols", "Related
   Symbols". A cell that an earlier call of the chat deleted has its own message, also when the deletion is shown to the
   user (pendingDeletions): a model that deletes a cell to write it again elsewhere otherwise takes the cell for moved. *)
cellPosition // beginDefinition;

cellPosition[ record_Association, cells_List, spec_String ] := With[
    { id = Replace[ StringDelete[ cleanID @ spec, { StartOfString ~~ "#", WhitespaceCharacter, "/" } ], n_ /; StringMatchQ[ n, DigitCharacter.. ] :> "c" <> n ] },
    First @ FirstPosition[
        ToLowerCase @ cells[[ All, "ID" ]],
        id,
        If[ MemberQ[ record[ "Deleted" ], id ] || MemberQ[ Lookup[ $cellTables[ $tableKey, "IDs" ], Values @ pendingDeletions @ record ], id ],
            toolError[ $deletedCellText, id, notebookName @ record ],
            toolError[ $unknownCellText, notebookLabel @ record, quoted @ spec, notebookName @ record ]
        ],
        { 1 }
    ]
];

cellPosition // endDefinition;

(* Ids of an earlier turn can be stale (docs/notebook-tools.md, Known Gaps) *)
$unknownCellText = "\
`1` has no cell `2`. Cell ids can change between turns, for example when the user accepts or rejects edits: \
GetOutline with notebook `3` gives the current ids.";

$deletedCellText = "\
`1` is not in `2` any more: an earlier call of this chat deleted it, with its content. If the cell is still needed, \
write it as a new cell (<cell style='...'>...</cell>, with after= or before= for its place). To move a cell, do not \
delete it: <cell id='c7' before='c2'/> moves it as it is.";


(* The cells that an argument names, in their order in the notebook: ids, and ranges such as c10-c20 (the cells from
   c10 to c20 in the notebook). All cells if it is not given, or "all". *)
cellsArgument // beginDefinition;

cellsArgument[ _Association, cells_List, _Missing ] := cells;

cellsArgument[ record_Association, cells_List, spec: _String | { ___String } ] := With[
    {
        items = listArgument[
            StringReplace[ spec, WhitespaceCharacter... ~~ ("-" | "\[Dash]") ~~ WhitespaceCharacter... -> "-" ],
            WhitespaceCharacter | "," | ";"
        ]
    },
    Which[
        ToLowerCase @ items === { "all" }, cells,
        items === { }, toolError[ $cellsText, quoted @ spec ],
        True, cells[[ Union @@ (cellRange[ record, cells, # ] & /@ items) ]]
    ]
];

cellsArgument // endDefinition;

$cellsText = "The parameter cells names no cell (`1`): give ids and ranges, e.g. \"c3, c10-c20\", or leave it out for all cells.";


(* The positions that one item of cells names: a cell, or the cells from one to another *)
cellRange // beginDefinition;

cellRange[ record_Association, cells_List, item_String ] := Replace[
    cellPosition[ record, cells, # ] & /@ StringSplit[ item, "-" ],
    {
        { position_ } :> { position },
        { from_, to_ } :> Range @@ Sort @ { from, to },
        _ :> toolError[ "`1` in the parameter cells is not a cell id or a range of two ids such as c10-c20.", quoted @ item ]
    }
];

cellRange // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*readEntries*)

(* Cells (of notebookCells) with their expressions ("Cell", with the CellObject as Chatbook's option) *)
cellEntries // beginDefinition;

cellEntries[ _Association, { } ] := { };

(* The item cells of a section are read, without the ones that the user excluded from chats. Its "Cell" only says what it
   is, since it is no cell. If the user excluded all of its items, it is one of them, so that the section is excluded. *)
cellEntries[ record_Association, cells: { __Association } ] /; AnyTrue[ cells, sectionQ ] := With[
    { read = Lookup[ #, "Cells", { # } ] & /@ cells },
    MapThread[
        Function[ { cell, items },
            If[ sectionQ @ cell,
                With[ { included = Select[ items, ! chatExcludedQ @ #[ "Cell" ] & ] },
                    <|
                        cell,
                        "Cell"  -> If[ included === { } && items =!= { }, items[[ 1, "Cell" ]], Cell[ "", cell[ "Section", "Format" ] ] ],
                        "Cells" -> included
                    |>
                ],
                First @ items
            ]
        ],
        { cells, TakeList[ cellEntries[ record, Flatten @ read ], Length /@ read ] }
    ]
];

cellEntries[ record_Association, cells: { __Association } ] := With[
    { read = notebookFrontEnd[ "Read", record[ "Notebook" ], cells[[ All, "Object" ]] ] },
    If[ ! MatchQ[ read, { __Cell } ] || Length @ read =!= Length @ cells,
        toolError[ "The front end could not read the cells of `1`.", notebookLabel @ record ]
    ];
    MapThread[ <| #1, "Cell" -> Append[ #2, CellObject -> #1[ "Object" ] ] |> &, { cells, read } ]
];

cellEntries // endDefinition;


(* Cells as the model gets them: each with its text in the cell syntax ("Text", whose body is cut at limit characters)
   and the body alone ("Body"). The cells that the user excluded from chats (chatExcludedQ, the test of the notebook
   context) are left out: no tool shows, finds or changes them, and a result says how many it left out
   (excludedNote). With a budget of characters (as shownCells counts them), the cells after the first one that takes
   the texts past it are not converted: their entries have no "Text" and "Body" (textEntry adds them). *)
readEntries // beginDefinition;

readEntries[ record_Association, cells_List, limit_ ] := readEntries[ record, cells, limit, Infinity ];

readEntries[ record_Association, cells_List, limit_, budget_ ] := Module[ { total = 0 },
    Map[
        If[ total > budget,
            #,
            With[ { entry = textEntry[ #, limit ] }, total += StringLength @ entry[ "Text" ] + 2; entry ]
        ] &,
        Select[ cellEntries[ record, cells ], ! chatExcludedQ @ #[ "Cell" ] & ]
    ]
];

readEntries // endDefinition;


textEntry // beginDefinition;

(* A section also has a "Summary" for an outline *)
textEntry[ entry_Association? sectionQ, limit_ ] := With[
    { cells = entry[[ "Cells", All, "Cell" ]] },
    { text = sectionString[ entry[ "Section" ], cells, limit === Infinity ] },
    <| entry, "Text" -> text, "Body" -> cellBody @ text, "Summary" -> sectionSummary[ entry[ "Section" ], cells ] |>
];

textEntry[ entry_Association, limit_ ] := With[ { text = cellText[ entry[ "Cell" ], limit ] },
    <| entry, "Text" -> text, "Body" -> cellBody @ text |>
];

textEntry // endDefinition;


(* A line of a result about the cells that it leaves out *)
excludedNote // beginDefinition;
excludedNote[ 0 ] := { };
excludedNote[ 1 ] := "[1 cell that the user excluded from AI chats is left out.]";
excludedNote[ n_Integer ] := "[" <> ToString @ n <> " cells that the user excluded from AI chats are left out.]";
excludedNote // endDefinition;


(* The entry of the cell that the model names, with its whole text *)
namedEntry // beginDefinition;

namedEntry[ record_Association, cells_List, spec_String ] := With[ { cell = cells[[ cellPosition[ record, cells, spec ] ]] },
    First[
        readEntries[ record, { cell }, Infinity ],
        toolError[
            "`1` of `2` is a cell that the user excluded from AI chats, so it is not read or changed. Nothing was written.",
            cell[ "ID" ],
            notebookLabel @ record
        ]
    ]
];

namedEntry // endDefinition;


(* A cell in the cell syntax. The body of a generated cell is not exact, and a graphic in it is a link, as it is in
   the other cells (a multimodal chat gets the images of the first links of a result). Audio and video are links too
   (see $uriBoxWrappers). *)
cellText // beginDefinition;

cellText[ cell_Cell, limit_ ] := With[
    {
        text = Block[ { $uriBoxWrappers = False },
            CellToString[
                cell,
                "IncludeXML"          -> True,
                "PreserveBoxes"       -> Automatic,
                "MaxCellStringLength" -> limit,
                Sequence @@ If[ limit === Infinity, { "MaxOutputCellStringLength" -> Infinity }, { } ]
            ]
        ]
    },
    If[ StringQ @ text, text, throwInternalFailure @ cellText[ cell, limit ] ]
];

cellText // endDefinition;


(* The body of a cell in the cell syntax: the lines between its tags *)
cellBody // beginDefinition;

cellBody[ text_String ] := First[
    StringCases[ text, RegularExpression[ "(?s)\\A<cell[^\\n]*\\n(.*)\\n</cell>\\z" ] :> "$1", 1 ],
    throwInternalFailure @ cellBody @ text
];

cellBody // endDefinition;


(* Cells that an evaluation makes are not written as text. The checkboxes of a definition notebook have the style of an
   output too, but no evaluation made them. Their boxes are lost in text too, so only a section can change them. *)
generatedCellQ // beginDefinition;
generatedCellQ[ cell_Cell ] := MatchQ[ cell, Cell[ __, $$generatedCellStyle, ___ ] ] && ! checkboxCellQ @ cell;
generatedCellQ // endDefinition;


checkboxCellQ // beginDefinition;
checkboxCellQ[ cell_Cell ] := IntersectingQ[ Last @ cellStyleAndTags @ cell, { "CheckboxCell", "CategoriesCell" } ];
checkboxCellQ // endDefinition;

$generatedCellText = "\
`1` is a generated cell (an output, a message, a print): its content is not written as text. Write its Input cell \
with evaluate: true, which replaces its outputs. A tag without content moves a generated cell as it is \
(<cell id='c48' after='c47'/>) or deletes it (<cell id='c48' delete='true'/>). Nothing was written.";


(* Ends the tool if one of the cells (entries) is locked in the notebook for what the call does to it (lockedEntries) *)
requireUnlocked // beginDefinition;

requireUnlocked[ record_Association, entries_List, removed_List ] := Replace[
    lockedEntries[ record, entries, removed ],
    locked: { __ } :> toolError[
        "Locked in `1`: `2`. A cell that the user or the author of the notebook made not editable is not changed, \
moved or deleted. One that is only not deletable can be changed in its place, but not moved or deleted. Nothing was written.",
        notebookLabel @ record,
        StringRiffle[ DeleteDuplicates @ locked[[ All, "ID" ]], ", " ]
    ]
];

requireUnlocked // endDefinition;


(* Ends the tool if the notebook is locked: not editable, or not deletable, as the front end resolves the two options.
   A cell that is added to it would be one that the user can't edit or delete either. *)
requireNotebookUnlocked // beginDefinition;

requireNotebookUnlocked[ record_Association ] :=
    If[ MemberQ[ notebookFrontEnd[ "NotebookLocks", record[ "Notebook" ] ], False ],
        toolError[
            "`1` is locked: the user or the author of the notebook made it not editable or not deletable, so no cell \
is added to it. Nothing was written.",
            quoted @ inlineText @ record[ "Title" ]
        ]
    ];

requireNotebookUnlocked // endDefinition;


(* Those of the entries that are locked, as the front end resolves the options Editable and Deletable (the cell's own, or
   those of its notebook or stylesheet). A cell that is not editable is locked. One that is only not deletable is locked
   if the call deletes or moves it, which the ids removed tell (a move deletes the cell and inserts it again). Some
   generated cells are not editable by their style (a Message), and none is edited by hand, so that alone does not lock
   them. *)
lockedEntries // beginDefinition;

lockedEntries[ _Association, { }, _List ] := { };

lockedEntries[ record_Association, entries: { __Association }, removed_List ] := With[
    { locks = notebookFrontEnd[ "Locks", record[ "Notebook" ], entries[[ All, "Object" ]] ] },
    Pick[
        entries,
        MapThread[
            Function[ { entry, lock },
                Switch[ lock,
                    { False, False }, True,
                    { False, _ }, ! generatedCellQ @ entry[ "Cell" ],
                    { _, False }, MemberQ[ removed, entry[ "ID" ] ],
                    _, False
                ]
            ],
            { entries, locks }
        ]
    ]
];

lockedEntries // endDefinition;


(* Cells in the cell syntax, as many as fit into $readBudget (at least one), with a note on the ones that do not, and
   one on excluded cells that were left out. The entries can be those of readEntries with the budget $readBudget. *)
shownCells // beginDefinition;

shownCells[ entries_List, excluded_Integer ] := With[
    { shown = Min[ Length @ entries, Max[ 1, LengthWhile[ Accumulate[ StringLength @ DeleteMissing @ entries[[ All, "Text" ]] + 2 ], LessEqualThan @ $readBudget ] ] ] },
    StringRiffle[
        Flatten @ {
            entries[[ ;; shown, "Text" ]],
            If[ shown < Length @ entries,
                StringJoin[
                    "[Not shown: ", entries[[ shown + 1, "ID" ]], " and the ", ToString[ Length @ entries - shown - 1 ],
                    " cells after it. Read them with ReadCells, cells \"", entries[[ shown + 1, "ID" ]], "-", entries[[ -1, "ID" ]], "\".]"
                ],
                { }
            ],
            excludedNote @ excluded
        },
        "\n\n"
    ]
];

shownCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ListNotebooks*)
listNotebooks // beginDefinition;

listNotebooks[ _Association ] := Module[ { user, snapshots },
    user      = userNotebook[ ];
    snapshots = chatSnapshots[ ];
    Developer`WriteRawJSONString[
        <|
            "notebooks" -> Map[
                Function[ entry, <|
                    "id"       -> entry[ "ID" ],
                    "title"    -> Replace[ entry[ "Title" ], None -> Null ],
                    "file"     -> Replace[ entry[ "File" ], None -> Null ],
                    "modified" -> entry[ "Modified" ],
                    "cells"    -> Count[ notebookFrontEnd[ "Cells", entry[ "NotebookObject" ] ], _CellObject ],
                    "current"  -> entry[ "NotebookObject" ] === user,
                    "snapshot" -> First[ Keys @ Select[ snapshots, sameSourceQ[ #[ "Source" ], entry[ "NotebookObject" ] ] & ], Null ]
                |> ],
                listedNotebooks[ ]
            ],
            "snapshots" -> KeyValueMap[
                <|
                    "notebook" -> #1,
                    "title"    -> #2[ "Title" ],
                    "source"   -> Replace[ #2[ "Source" ], { _NotebookObject :> #2[ "SourceID" ], None -> Null } ],
                    "edited"   -> ListQ @ #2[ "Edits" ]
                |> &,
                snapshots
            ]
        |>,
        "Compact" -> True
    ]
];

listNotebooks // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*OpenNotebook*)

(* A new notebook is opened as a snapshot. Any other notebook is read as the reading tools read it: an open notebook as
   it is, and a file that is not open as a snapshot. *)
openNotebook // beginDefinition;

openNotebook[ args_Association ] := If[ MissingQ @ args[ "notebook" ],
    requireFrontEnd[ ];
    withRecord[ newSnapshot @ openSource @ args[ "notebook" ], openedNotebook ],
    withNotebook[ args[ "notebook" ], openedNotebook ]
];

openNotebook // endDefinition;


(* A line about the notebook of a record, and then its cells as ReadCells shows them, so that no ReadCells call is
   needed, or an outline if they do not fit into one result *)
openedNotebook // beginDefinition;

openedNotebook[ record_Association ] := Module[ { cells, entries, page },
    cells   = namedCells @ record;
    entries = readEntries[ record, cells, $cellLength, $readBudget ];
    page    = Take[ cells, UpTo @ $outlineLimit ];
    StringJoin[
        notebookLabel @ record, ": ",
        Replace[
            record[ "Source" ],
            {
                record[ "Notebook" ] :> "an open notebook",
                _NotebookObject      :> "a snapshot of the notebook " <> record[ "SourceID" ],
                None                 :> "a snapshot of a new notebook",
                file_                :> "a snapshot of " <> inlineText @ file
            }
        ],
        If[ ListQ @ record[ "Edits" ], " with your edits", "" ],
        ", ", ToString @ Length @ cells, " cells.",
        Which[
            cells === { },
                "",
            (* an entry without a text comes after the texts that went past the budget *)
            Total[ StringLength @ DeleteMissing @ entries[[ All, "Text" ]] + 2 ] <= $readBudget,
                "\n\n" <> shownCells[ entries, Length @ cells - Length @ entries ],
            True,
                " They do not fit into one result, so this is an outline (id, style, start of content):\n" <> outlinePage[
                    If[ KeyExistsQ[ #, "Text" ], #, textEntry[ #, $cellLength ] ] & /@ Select[ entries, MemberQ[ page[[ All, "UUID" ]], #[ "UUID" ] ] & ],
                    1, Length @ page, Length @ cells
                ]
        ]
    ]
];

openedNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GetOutline*)
getOutline // beginDefinition;

getOutline[ args_Association ] := withNotebook[ args[ "notebook" ], Function[ record,
    Module[ { cells, offset, limit, page },
        cells  = namedCells @ record;
        offset = countArgument[ args[ "offset" ], "offset", 1 ];
        limit  = Min[ countArgument[ args[ "limit" ], "limit", $outlineLimit ], $maxOutlineLimit ];
        Which[
            cells === { },
                notebookLabel @ record <> " has no cells.",
            offset > Length @ cells,
                toolError[ "The offset `1` is past the last cell: `2` has `3` cells.", offset, record[ "Name" ], Length @ cells ],
            True,
                page = Take[ cells, { offset, Min[ Length @ cells, offset + limit - 1 ] } ];
                StringJoin[
                    notebookLabel @ record, ", ", ToString @ Length @ cells, " cells (id, style, start of content):\n",
                    outlinePage[ readEntries[ record, page, $cellLength ], offset, Length @ page, Length @ cells ]
                ]
        ]
    ]
] ];

getOutline // endDefinition;


(* One line per cell (its id, its style and the start of its content) for the entries of count cells that start at
   the offset-th of total cells, with a note on excluded cells among them, and one if they end before the last cell *)
outlinePage // beginDefinition;

outlinePage[ entries_List, offset_Integer, count_Integer, total_Integer ] := With[ { last = offset + count - 1 },
    StringRiffle[
        Flatten @ {
            StringJoin[ #[ "ID" ], " (", StringRiffle[ cellStyles @ #[ "Cell" ], ", " ], ") ", preview @ Lookup[ #, "Summary", #[ "Body" ] ] ] & /@ entries,
            excludedNote[ count - Length @ entries ],
            If[ last < total,
                StringTemplate[ "[Cells `1`-`2` of `3`. GetOutline with offset `4` gives the next ones.]" ][ offset, last, total, last + 1 ],
                { }
            ]
        },
        "\n"
    ]
];

outlinePage // endDefinition;


preview // beginDefinition;

preview[ body_String ] := With[ { line = StringTrim @ StringReplace[ body, ("\r\n" | "\n" | "\r").. -> " " ] },
    If[ StringLength @ line > $previewLength, StringTake[ line, $previewLength ] <> "\[Ellipsis]", line ]
];

preview // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ReadCells*)
readCells // beginDefinition;

(* cells "selection" gives what NotebookReader gives by default, for a chat that has this tool instead of it
   (selectTools): the notebook context as it is now, with the selection marked (readUserNotebook in
   ChatModes/Context.wl). That is the notebook the user is working in, with the limits of the context: notebook and
   full have no effect, and the result names the notebook. It is read instead of withNotebook and never inside it:
   both evaluate with the notebook's cell table (withCellTable), and the outer one would write its originals over the
   ones that the inner one recorded, so that a later WriteCells rewrites exact content. So a selection read has no
   note about what the user did with shown changes, and shows the cells that show a deletion of the turn
   (docs/notebook-tools.md, Known Gaps). *)
readCells[ args_Association ] /; selectionReadQ @ args[ "cells" ] := Replace[
    $ChatHandlerData[ "ChatNotebookSettings" ],
    {
        settings_Association :> readUserNotebook[ settings, "selection", 1 ],
        _ :> toolError[ "cells \"selection\" needs a chat: there is no user notebook to read here." ]
    }
];

readCells[ args_Association ] := withNotebook[ args[ "notebook" ], Function[ record,
    With[ { cells = cellsArgument[ record, namedCells @ record, args[ "cells" ] ] },
        If[ cells === { },
            notebookLabel @ record <> " has no cells.",
            With[ { entries = readEntries[ record, cells, If[ booleanArgument[ args[ "full" ], "full" ], Infinity, $cellLength ], $readBudget ] },
                shownCells[ entries, Length @ cells - Length @ entries ]
            ]
        ]
    ]
] ];

readCells // endDefinition;


(* Whether a value of ReadCells' cells means the cells around the user's selection: "selection" in any letter case,
   with white space or quotes around it. A Common symbol: the label of such a call (notebookToolCallLabels) and what
   Chatbook does with its result (checkToolMarkdownOutput in SendChat.wl) are NotebookReader's. *)
selectionReadQ // beginDefinition;
selectionReadQ[ cells_String ] := cleanID @ cells === "selection";
selectionReadQ[ _ ] := False;
selectionReadQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*SearchNotebook*)
searchNotebook // beginDefinition;

searchNotebook[ args_Association ] := withNotebook[ args[ "notebook" ], Function[ record,
    Module[ { query, pattern, styles, limit, cells, entries, excluded, matches, incomplete, notes },
        query    = Replace[ args[ "query" ], Except[ _String ] :> missingArgument[ "query" ] ];
        pattern  = If[ booleanArgument[ args[ "regex" ], "regex" ], regexPattern @ query, query ];
        styles   = Replace[ args[ "styles" ], s: Except[ _Missing ] :> ToLowerCase @ listArgument[ s, "," | ";" ] ];
        limit    = Min[ countArgument[ args[ "limit" ], "limit", $searchLimit ], $maxSearchLimit ];
        cells    = cellsArgument[ record, namedCells @ record, args[ "cells" ] ];
        entries  = readEntries[ record, cells, Infinity ];
        (* with styles, this also counts excluded cells of other styles *)
        excluded = Length @ cells - Length @ entries;
        If[ ListQ @ styles, entries = Select[ entries, IntersectingQ[ styles, ToLowerCase @ cellStyles @ #[ "Cell" ] ] & ] ];
        { matches, incomplete } = Reap[
            TimeConstrained[ Catenate[ cellMatches[ #, pattern ] & /@ entries ], $searchTimeLimit, $TimedOut ],
            $incompleteSearch
        ];
        notes = StringJoin[ "\n" <> # & /@ Flatten @ { incompleteNote @ Flatten @ incomplete, excludedNote @ excluded } ];
        Which[
            matches === $TimedOut,
                toolError[ "The search took longer than `1` seconds. Use a simpler regular expression.", $searchTimeLimit ],
            matches === { },
                "No matches for " <> quoted @ query <> " in " <> notebookLabel @ record <> "." <> notes,
            True,
                StringJoin[
                    ToString @ Length @ matches, If[ Length @ matches === 1, " match", " matches" ], " for ", quoted @ query,
                    " in ", notebookLabel @ record, " (id (style) line:column: the line):\n",
                    StringRiffle[ Take[ matches, UpTo @ limit ], "\n" ],
                    If[ Length @ matches > limit, "\n" <> moreMatchesNote[ Drop[ matches, limit ], limit ], "" ],
                    notes
                ]
        ]
    ]
] ];

searchNotebook // endDefinition;


(* The note on the matches that a result does not show (lines of cellMatches, which start with the id of their cell):
   it names their cells, since a model otherwise takes the cells that it was shown for all that have a match *)
moreMatchesNote // beginDefinition;

moreMatchesNote[ matches: { __String }, limit_Integer ] := With[
    { ids = DeleteDuplicates[ First @ StringSplit[ #, " ", 2 ] & /@ matches ] },
    StringJoin[
        "[These are the first ", ToString @ limit, ". The other ", ToString @ Length @ matches, " are in ",
        StringRiffle[ Take[ ids, UpTo @ $maxPlaces ], ", " ], If[ Length @ ids > $maxPlaces, ", ...", "" ],
        ": limit shows more, and cells and styles narrow a search.]"
    ]
];

moreMatchesNote // endDefinition;


(* The note on the cells where the regular expression engine gave up (cellMatches): a match there may be missed *)
incompleteNote // beginDefinition;
incompleteNote[ { } ] := { };
incompleteNote[ ids: { __String } ] := StringJoin[
    "[The regular expression is too complex to search all of ", StringRiffle[ Take[ ids, UpTo @ $maxPlaces ], ", " ],
    If[ Length @ ids > $maxPlaces, ", ...", "" ], ", so a match there may be missed. Use a simpler regular expression.]"
];
incompleteNote // endDefinition;


regexPattern // beginDefinition;

regexPattern[ query_String ] := With[ { pattern = RegularExpression @ query },
    If[ ListQ @ Quiet @ Check[ StringPosition[ "", pattern ], $Failed ],
        pattern,
        toolError[ "`1` is not a valid regular expression.", quoted @ query ]
    ]
];

regexPattern // endDefinition;


(* The matches of the pattern in the body of a cell, each as "id (style) line:column: the line of the match" (a long
   line is shortened around the match). A regular expression that backtracks too much makes the engine give up at
   some place of the body (RegularExpression::maxrec): the matches before that place are kept (so the assignment is
   inside Check, which then gives its second argument), and the id of the cell is sown for incompleteNote. *)
cellMatches // beginDefinition;

cellMatches[ entry_Association, pattern_ ] := Module[ { body, lines, positions },
    body  = entry[ "Body" ];
    lines = lineStarts @ body;
    Quiet[
        Check[
            positions = StringPosition[ body, pattern, Overlaps -> False ],
            Sow[ entry[ "ID" ], $incompleteSearch ],
            RegularExpression::maxrec
        ],
        RegularExpression::maxrec
    ];
    Function[ { start, end },
        Module[ { line, lineStart, lineEnd, from, to },
            line      = LengthWhile[ lines, LessEqualThan @ start ];
            lineStart = lines[[ line ]];
            lineEnd   = If[ line < Length @ lines, lines[[ line + 1 ]] - 2, StringLength @ body ];
            { from, to } = If[ lineEnd - lineStart < $snippetLength,
                { lineStart, lineEnd },
                { Max[ lineStart, start - Quotient[ $snippetLength, 3 ] ], Min[ lineEnd, Max[ end, start + $snippetLength ] ] }
            ];
            StringJoin[
                entry[ "ID" ], " (", StringRiffle[ cellStyles @ entry[ "Cell" ], ", " ], ") ",
                ToString @ line, ":", ToString[ start - lineStart + 1 ], ": ",
                If[ from > lineStart, "\[Ellipsis]", "" ], StringTake[ body, { from, to } ], If[ to < lineEnd, "\[Ellipsis]", "" ]
            ]
        ]
    ] @@@ positions
];

cellMatches // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*EditInCell*)

(* The body of the cell as ReadCells shows it, the replacements, and then cellsFromString with the cell as the
   existing one, so that what the edits leave alone is written back as it was. Its own errors name the cell together
   with its notebook (cellName): a model that left out notebook may have read the text in another notebook (GH#1964).
   The errors of namedEntry and requireUnlocked, which WriteCells shares, name the notebook too (GH#2016). *)
editInCell // beginDefinition;

editInCell[ args_Association ] := withSnapshot[ args[ "notebook" ], Function[ record,
    Module[ { evaluate, entry, id, uuid, cellName, body, cell },
        evaluate = booleanArgument[ args[ "evaluate" ], "evaluate" ];
        entry    = namedEntry[ record, namedCells @ record, stringArgument[ args[ "cell" ], "cell" ] ];
        id       = entry[ "ID" ];
        uuid     = entry[ "UUID" ];
        cellName = id <> " of " <> notebookLabel @ record;
        If[ generatedCellQ @ entry[ "Cell" ] || checkboxCellQ @ entry[ "Cell" ], toolError[ $generatedCellText, cellName ] ];
        body     = Fold[ editedText[ cellName, ## ] &, entry[ "Body" ], editsArgument @ args[ "edits" ] ];
        If[ sectionQ @ entry, Return[ editSection[ record, id, cellName, body ], Module ] ];
        requireUnlocked[ record, { entry }, { } ];
        (* The body is read as WriteCells reads it, so code can have a </cell> in a string or a comment. Edits that
           make more than one cell tag of it are the model's: *)
        cell     = Replace[
            convertCells[ "<cell id='" <> id <> "'>\n" <> body <> "\n</cell>", <| id -> entry[ "Cell" ] |> ],
            {
                { edited_ } :> edited[ "Cell" ],
                _ :> toolError[
                    "The edits put a cell tag into `1`, which is one cell. Write a < that is text as &lt; in text; \
in code, a cell tag can only be inside of a string or a comment. Nothing was written.",
                    cellName
                ]
            }
        ];
        (* An edit of the label of a link changes nothing: the link is written back as what it stands for *)
        If[ First @ cell === First @ entry[ "Cell" ], toolError[ $unchangedCellText, cellName ] ];
        applyWrites[ record, { { "Replace", uuid, withUUID[ cell, uuid ] } }, { uuid } ];
        StringJoin[
            "Edited ", id, " of ", record[ "Name" ], ". It now reads:\n",
            StringRiffle[ readEntries[ record, Select[ notebookCells @ record, #[ "UUID" ] === uuid & ], $cellLength ][[ All, "Text" ]], "\n\n" ],
            If[ evaluate, "\n\n" <> evaluationText @ evaluateCells[ record, { uuid } ], "" ]
        ]
    ]
] ];

editInCell // endDefinition;


(* The edited text of a section is written as WriteCells writes the block *)
editSection // beginDefinition;

editSection[ record_Association, id_String, cellName_String, body_String ] := Module[ { plan },
    seeCells @ { id };
    plan = writePlan[ record, notebookCells @ record, "<cell id='" <> id <> "'>\n" <> body <> "\n</cell>" ];
    If[ plan[ "Writes" ] === { }, toolError[ $unchangedCellText, cellName ] ];
    applyPlan[ record, plan ];
    "Edited " <> cellName <> ". " <> sectionsText @ plan
];

editSection // endDefinition;

$unchangedCellText = "\
The edits leave `1` as it was. The label of a link like ![label](expression://content-id) is only a preview, and an \
edit of it changes nothing: to change what a link stands for, use the link in code. Nothing was written.";


(* Text with an edit { oldText, newText, count } applied. cellName is what its errors call the cell: its id and
   notebook. *)
editedText // beginDefinition;

editedText[ cellName_String, text_String, { old_String, new_String, count_Integer } ] := With[ { n = StringCount[ text, old ] },
    Which[
        n === 0,
            toolError[
                "The oldText `1` does not occur in the content of `2`. Copy it exactly from ReadCells. Nothing was written.",
                quoted @ old, cellName
            ],
        n =!= count,
            toolError[
                "The oldText `1` occurs `2` times in the content of `3`, not `4`. It also matches inside longer names: \
make it longer to change only some of them, or give count `2` to change all. Nothing was written. The places \
(line:column and the text there): `5`",
                quoted @ old, n, cellName, count, matchPlaces[ text, old ]
            ],
        True,
            StringReplace[ text, old -> new ]
    ]
];

editedText // endDefinition;


(* Where a text occurs in a body, for a message: the line and column of each place (the first $maxPlaces) with the
   text around it *)
matchPlaces // beginDefinition;

matchPlaces[ body_String, text_String ] := With[
    { starts = StringPosition[ body, text, Overlaps -> False ][[ All, 1 ]], lines = lineStarts @ body },
    StringRiffle[
        Append[
            Function[ start,
                With[ { line = LengthWhile[ lines, LessEqualThan @ start ] },
                    StringJoin[
                        ToString @ line, ":", ToString[ start - lines[[ line ]] + 1 ], " ",
                        inlineText @ StringTake[ body, { Max[ 1, start - 8 ], Min[ StringLength @ body, start + StringLength @ text + 7 ] } ]
                    ]
                ]
            ] /@ Take[ starts, UpTo @ $maxPlaces ],
            If[ Length @ starts > $maxPlaces, "...", Nothing ]
        ],
        " | "
    ]
];

matchPlaces // endDefinition;


(* The positions at which the lines of a text start *)
lineStarts // beginDefinition;
lineStarts[ text_String ] := Prepend[ StringPosition[ text, "\n" ][[ All, 1 ]] + 1, 1 ];
lineStarts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*convertCells*)

(* What cellsFromString makes of text, with what reading recorded for the cells: a record for each cell tag. cells
   gives the existing cell of an id: an association, or a function that is asked for each tag with an id. A text that
   cellsFromString refuses ends the tool with its message, which names the cell (a new one by the number of its tag). *)
convertCells // beginDefinition;

convertCells[ text_String, cells_ ] := Replace[
    cellsFromString[ text, "Cells" -> cells, "Originals" -> $cellOriginals, "ExtraAttributes" -> $writeAttributes ],
    {
        records: { KeyValuePattern[ "Cell" -> _ ]... } :> records,
        failure: Failure[ "CellSyntax", _Association ] :> toolError[ "`1` Nothing was written.", failureMessage @ failure ],
        other_ :> throwInternalFailure @ convertCells[ text, cells, other ]
    }
];

convertCells // endDefinition;


(* A cell as the tools write it: with its ExpressionUUID, which the front end gives the cell that it writes *)
withUUID // beginDefinition;
withUUID[ cell_Cell, uuid_String ] := Append[ DeleteCases[ cell, (ExpressionUUID | CellObject) -> _ ], ExpressionUUID -> uuid ];
withUUID // endDefinition;


(* Applies writes to a snapshot. edited are the ExpressionUUIDs of the cells that were replaced. *)
applyWrites // beginDefinition;

applyWrites[ _Association, { }, _List ] := Null;

applyWrites[ record_Association, writes_List, edited_List ] := With[ { handle = record[ "Name" ] },
    If[ notebookFrontEnd[ "Write", record[ "Notebook" ], writes ] === $Failed,
        toolError[ "The front end could not write all of it to `1`. ReadCells shows what it holds now.", notebookLabel @ record ]
    ];
    $snapshots[[ handle, "Edits" ]] = Union[ Replace[ $snapshots[ handle, "Edits" ], None -> { } ], edited ];
];

applyWrites // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*WriteCells*)
writeCells // beginDefinition;

writeCells[ args_Association ] := withSnapshot[ args[ "notebook" ], Function[ record,
    Module[ { evaluate, plan, parts, evaluated },
        evaluate  = booleanArgument[ args[ "evaluate" ], "evaluate" ];
        plan      = writePlan[ record, notebookCells @ record, Replace[ args[ "cells" ], Except[ _String ] :> missingArgument[ "cells" ] ] ];
        applyPlan[ record, plan ];
        (* what was done, with the new cells by their places: "changed c5; new c7 (Text) after c5; deleted c4" *)
        parts     = Cases[
            Flatten @ { "changed" -> plan[ "Changed" ], "new" -> { # } & /@ newCellPlaces @ plan, "moved" -> plan[ "Moved" ], "deleted" -> plan[ "Deleted" ] },
            (name_ -> ids: { __ }) :> name <> " " <> StringRiffle[ ids, ", " ]
        ];
        evaluated = If[ evaluate, evaluateCells[ record, plan[ "Written" ] ], None ];
        StringRiffle[
            {
                Which[
                    parts =!= { }, "Wrote to " <> record[ "Name" ] <> ": " <> StringRiffle[ parts, "; " ] <> ".",
                    (* cells that were only named to be evaluated: *)
                    MatchQ[ evaluated, { __ } ], Nothing,
                    True, $nothingChangedText
                ],
                If[ plan[ "Sections" ] === <| |>, Nothing, sectionsText @ plan ],
                If[ evaluate, evaluationText @ evaluated, Nothing ]
            },
            "\n\n"
        ]
    ]
] ];

writeCells // endDefinition;


(* Applies a plan of writePlan, unless a cell or the notebook is locked for it *)
applyPlan // beginDefinition;

applyPlan[ record_Association, plan_Association ] := (
    requireUnlocked[ record, plan[ "Touched" ], Join[ plan[ "Moved" ], plan[ "Deleted" ] ] ];
    If[ plan[ "New" ] =!= <| |> || plan[ "Sections" ] =!= <| |>, requireNotebookUnlocked @ record ];
    applyWrites[ record, plan[ "Writes" ], plan[ "Edited" ] ];
    If[ plan[ "Deleted" ] =!= { },
        $snapshots[[ record[ "Name" ], "Deleted" ]] = Join[ $snapshots[ record[ "Name" ], "Deleted" ], plan[ "Deleted" ] ]
    ];
);

applyPlan // endDefinition;


(* What the sections that a plan changed hold now: the text of a block can be a few changes, whose result the model would
   otherwise read again. So it has seen them. *)
sectionsText // beginDefinition;

sectionsText[ plan_Association ] := (
    seeCells @ Keys @ plan[ "Sections" ];
    StringRiffle[ KeyValueMap[ #1 <> " is now: " <> #2 &, plan[ "Sections" ] ], "\n" ]
);

sectionsText // endDefinition;

$nothingChangedText = "\
Nothing was changed: the cells read as before. Attributes that a tag leaves out keep their values: to remove one, \
give it empty, e.g. <cell id='c3' CellTags=''/>.";


(* The new cells of a plan for the result, a text for each run of them in the notebook that says where the run is:
   "c7 (Text), c8 (Text) after c5" *)
newCellPlaces // beginDefinition;

newCellPlaces[ plan_Association ] := With[ { order = plan[ "Order" ], new = plan[ "New" ] },
    Function[ run,
        StringJoin[
            StringRiffle[ Lookup[ new, order[[ run ]] ], ", " ],
            Which[
                Last @ run === Length @ order, " at the end",
                First @ run === 1, " at the start",
                True, " after " <> $cellIDFunction @ order[[ First @ run - 1 ]]
            ]
        ]
    ] /@ Split[ Flatten @ Position[ order, _? (KeyExistsQ[ new, # ] &), { 1 }, Heads -> False ], #2 === #1 + 1 & ]
];

newCellPlaces // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*writePlan*)

(* What a WriteCells call does to a snapshot whose cells are given:
     "Writes"   the writes for the front end
     "Edited"   the ExpressionUUIDs of the cells that read differently afterwards, which a later tag may not write
                (planTag)
     "Written"  those of the cells that the text names or makes, which evaluate evaluates
     "Touched"  the entries of the cells that the writes replace, move or delete, which must not be locked for that
                (requireUnlocked)
     "Changed", "Moved", "Deleted"  their ids, for the result
     "New"      ExpressionUUID -> "id (styles)" of the new cells, for the result
     "Sections" name -> what it holds then (sectionSummary), for the sections that the text changes (planSection)
     "Order"    the ExpressionUUIDs of the notebook's cells as the writes so far leave them
     "Place"    the number of cells that the next new cell comes after (the end of the notebook at first)
     "Anchor"   the ExpressionUUID of the cell of the notebook that the place is after (planAfter), or None
     "Placed"   the cells that the writes put somewhere: ExpressionUUID -> the anchor that the place was after
   cellsFromString reads the whole text and gives a record for each cell tag, with the attributes after, before and
   delete as the tag has them. It asks for the cell of each id, which is read then (old has the entries by their ids).
   Everything is converted before anything is written, so a text that is refused ends the tool with nothing
   written. *)
writePlan // beginDefinition;

writePlan[ record_Association, all_List, text_String ] := Module[ { cells, old = <| |>, tags },
    cells = namedCells[ record, all ];
    tags  = convertCells[ text, Function[ id, existingCell[ old[ id ] = namedEntry[ record, cells, id ] ] ] ];
    Fold[
        planTag[ record, cells, #1, #2, Lookup[ old, #2[ "ID" ], None ] ] &,
        <|
            "Writes" -> { }, "Edited" -> { }, "Written" -> { }, "Touched" -> { }, "Changed" -> { }, "New" -> <| |>, "Moved" -> { },
            "Sections" -> <| |>, "Deleted" -> { }, "Order" -> all[[ All, "UUID" ]], "Place" -> Length @ all, "Anchor" -> None,
            "Placed" -> <| |>
        |>,
        tags
    ]
];

writePlan // endDefinition;


(* What cellsFromString takes as the existing cell of an entry: its cell, or the section with its item cells *)
existingCell // beginDefinition;

existingCell[ entry_Association? sectionQ ] := <|
    entry[ "Section" ],
    "Cells" -> entry[[ "Cells", All, "Cell" ]],
    "Seen"  -> MemberQ[ $cellTables[ $tableKey, "Seen" ], entry[ "ID" ] ]
|>;

existingCell[ entry_Association ] := entry[ "Cell" ];

existingCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*planTag*)

(* The plan with what one cell tag does. tag is its record of cellsFromString, and entry the cell that its id names
   (None for a tag without an id). *)
planTag // beginDefinition;

(* A new cell *)
planTag[ record_Association, cells_List, plan_Association, tag_Association, None ] :=
    With[ { name = "Cell tag " <> ToString @ tag[ "Tag" ] <> " (a new cell)" },
        Which[
            KeyExistsQ[ tag[ "Extra" ], "delete" ],
                toolError[ "`1` has delete, which needs the id of a cell. Nothing was written.", name ],
            generatedStyleQ @ tag,
                toolError[ $generatedCellText, name ],
            True,
                planNew[ planPlace[ record, cells, plan, tag[ "Extra" ], None ], tag[ "Cell" ] ]
        ]
    ];

(* A section that is one block. Its header is not touched, so to delete it is to leave it empty. *)
planTag[ record_Association, cells_List, plan_Association, tag_Association, entry_Association? sectionQ ] := With[
    {
        id    = entry[ "ID" ],
        items = If[ deleteQ @ tag, { }, tag[ "Cell" ] ]
    },
    Which[
        IntersectingQ[ Keys @ tag[ "Extra" ], { "after", "before" } ],
            toolError[ "`1` is a section of the notebook, which stays in its place: leave out after and before. Nothing was written.", id ],
        deleteQ @ tag && ! KeyExistsQ[ entry[ "Section" ], "NewItem" ],
            toolError[ "`1` is a section of the notebook that can't be left out: write what it should hold. Nothing was written.", id ],
        KeyExistsQ[ plan[ "Sections" ], id ],
            toolError[ $writtenTwiceText, id ],
        ! ListQ @ items || items[[ All, 2 ]] === entry[[ "Cells", All, "Cell" ]],
            planAfter[ record, cells, plan, entry, True ],
        True,
            planAfter[ record, cells, planSection[ plan, entry, items ], entry, True ]
    ]
];

(* A cell of the notebook. A tag without a body gives the styles and options of the cell, which keeps its content.
   A cell that reads as it did is left as it is, so that it stays the user's own cell (it is read without a record of
   it, since it is not the cell of the notebook). *)
planTag[ record_Association, cells_List, plan_Association, tag_Association, entry_Association ] :=
    Module[ { id, uuid, extra, body, cell, edited, moved },
        id    = entry[ "ID" ];
        uuid  = entry[ "UUID" ];
        extra = tag[ "Extra" ];
        body  = MatchQ[ tag[ "Cell" ], _Cell ];
        (* What an evaluation makes is not written as text: *)
        If[ body && (generatedCellQ @ entry[ "Cell" ] || checkboxCellQ @ entry[ "Cell" ] || generatedStyleQ @ tag), toolError[ $generatedCellText, id ] ];
        (* A body replaces all of a cell, so the model has to have seen all of it (seeCells): *)
        If[ body && ! MemberQ[ $cellTables[ $tableKey, "Seen" ], id ], toolError[ $notSeenText, id ] ];
        Which[
            ! MemberQ[ plan[ "Order" ], uuid ],
                toolError[
                    "`1` is written after this call deleted it. To move a cell, do not delete it: \
<cell id='`1`' before='c5'/> (or after=) moves it with its content. Nothing was written.",
                    id
                ],

            deleteQ @ tag,
                <| planRemove[ plan, uuid ], "Deleted" -> Append[ plan[ "Deleted" ], id ], "Touched" -> Append[ plan[ "Touched" ], entry ] |>,

            True,
                cell = withUUID[
                    Replace[
                        tag[ "Cell" ],
                        _Missing :> Cell[ First @ entry[ "Cell" ], Sequence @@ tag[ "Attributes", "Styles" ], Sequence @@ tag[ "Attributes", "Options" ] ]
                    ],
                    uuid
                ];
                (* a cell that is only moved is no edit *)
                edited = Block[ { $cellOriginals = None }, cellText[ cell, Infinity ] ] =!= entry[ "Text" ];
                (* the plan with the cell at the place that the tag names; a cell that is there already is not moved *)
                moved  = If[ IntersectingQ[ Keys @ extra, { "after", "before" } ],
                    planInsert[ planPlace[ record, cells, planRemove[ plan, uuid ], extra, entry ], { cell } ],
                    plan
                ];
                Which[
                    (* every tag is made from the cell as it was before the call, so a tag that writes a cell that an
                       earlier tag changed would undo that change (a body that reads as the cell did would be dropped).
                       A cell that was only moved is as it was, so a later tag can change it. *)
                    (edited || body || moved[ "Order" ] =!= plan[ "Order" ]) && MemberQ[ plan[ "Edited" ], uuid ],
                        toolError[ $writtenTwiceText, id ],

                    moved[ "Order" ] =!= plan[ "Order" ],
                        <|
                            moved,
                            "Edited"  -> Join[ plan[ "Edited" ], If[ edited, { uuid }, { } ] ],
                            "Changed" -> Join[ plan[ "Changed" ], If[ edited, { id }, { } ] ],
                            "Moved"   -> Append[ plan[ "Moved" ], id ],
                            "Touched" -> Append[ plan[ "Touched" ], entry ]
                        |>,
                    edited,
                        planAfter[
                            record,
                            cells,
                            <|
                                plan,
                                "Writes"  -> Append[ plan[ "Writes" ], { "Replace", uuid, cell } ],
                                "Edited"  -> Append[ plan[ "Edited" ], uuid ],
                                "Changed" -> Append[ plan[ "Changed" ], id ],
                                "Touched" -> Append[ plan[ "Touched" ], entry ],
                                "Written" -> Append[ plan[ "Written" ], uuid ]
                            |>,
                            entry,
                            True
                        ],
                    True,
                        planAfter[ record, cells, <| plan, "Written" -> Append[ plan[ "Written" ], uuid ] |>, entry, True ]
                ]
        ]
    ];

planTag // endDefinition;

$writtenTwiceText = "\
`1` has more than one tag that writes it. Each tag starts from the cell as it was before the call, so the later one \
would undo the earlier change. Write one tag for it with all of its changes: content, attributes, and after= or \
before= to move it. Nothing was written.";

$notSeenText = "\
`1` has not been shown whole in this chat (only cut, or as a line of an outline or a search), so its content is not \
replaced: read it with ReadCells first (full: true shows a long cell whole), or change a part of it with EditInCell. \
Nothing was written.";


deleteQ // beginDefinition;
deleteQ[ tag_Association ] := MatchQ[ ToLowerCase @ Lookup[ tag[ "Extra" ], "delete", "false" ], "true" | "yes" | "1" ];
deleteQ // endDefinition;


(* Whether a tag gives its cell the style of a generated cell *)
generatedStyleQ // beginDefinition;
generatedStyleQ[ tag_Association ] := AnyTrue[ tag[ "Attributes", "Styles" ], MatchQ[ $$generatedCellStyle ] ];
generatedStyleQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Plan steps*)

(* The item cells of a section as sectionItems gives them: { { i | None, Cell[ ... ] }, ... }, where i is the position of the
   item that a cell is or replaces. The items that none of them is are deleted, and a new one goes after the one before
   it, or after the header. The cell of checkboxes is locked, but checking one is what they are for, and nothing else of
   the cell changes. *)
planSection // beginDefinition;

planSection[ plan_Association, entry_Association, items_List ] := Module[ { old, kept, removed, new, at },
    old     = entry[ "Cells" ];
    kept    = DeleteCases[ items[[ All, 1 ]], None ];
    removed = old[[ Complement[ Range @ Length @ old, kept ] ]];
    at      = Function[ { p, uuid }, <| p, "Place" -> First @ FirstPosition[ p[ "Order" ], uuid ], "Anchor" -> uuid |> ];
    new     = Fold[
        Function[ { p, item },
            Replace[
                item,
                {
                    { None, cell_ } :> planInsert[ p, { withUUID[ cell, CreateUUID[ ] ] } ],
                    { i_, cell_ } /; cell === old[[ i, "Cell" ]] :> at[ p, old[[ i, "UUID" ]] ],
                    { i_, cell_ } :> With[ { uuid = old[[ i, "UUID" ]] },
                        <|
                            at[ p, uuid ],
                            "Writes"  -> Append[ p[ "Writes" ], { "Replace", uuid, withUUID[ cell, uuid ] } ],
                            "Edited"  -> Append[ p[ "Edited" ], uuid ],
                            "Touched" -> If[ entry[ "Section", "Format" ] === "Checkboxes", p[ "Touched" ], Append[ p[ "Touched" ], old[[ i ]] ] ]
                        |>
                    ]
                }
            ]
        ],
        at[ Fold[ planRemove, plan, removed[[ All, "UUID" ]] ], entry[ "UUID" ] ],
        items
    ];
    (* the new item cells have the id of the section too: a cell after them is after the section *)
    nameCells[ entry[ "ID" ], Join[ { entry[ "UUID" ] }, old[[ All, "UUID" ]], Complement[ new[ "Order" ], plan[ "Order" ] ] ] ];
    <|
        new,
        "Touched"  -> Join[ new[ "Touched" ], removed ],
        "Changed"  -> Append[ plan[ "Changed" ], entry[ "ID" ] ],
        "Sections" -> <| plan[ "Sections" ], entry[ "ID" ] -> sectionSummary[ entry[ "Section" ], items[[ All, 2 ]] ] |>
    |>
];

planSection // endDefinition;


(* A new cell at the place of the plan. It gets its ExpressionUUID here, so that its id is known at once. *)
planNew // beginDefinition;

planNew[ plan_Association, cell_Cell ] := With[ { new = withUUID[ cell, CreateUUID[ ] ] },
    (* the model wrote the cell, so it has seen all of it *)
    seeCells @ { $cellIDFunction @ new };
    <|
        planInsert[ plan, { new } ],
        "New" -> <| plan[ "New" ], cellUUID @ new -> $cellIDFunction @ new <> " (" <> StringRiffle[ cellStyles @ new, ", " ] <> ")" |>
    |>
];

planNew // endDefinition;


planInsert // beginDefinition;

planInsert[ plan_Association, new: { __Cell } ] := With[
    { order = plan[ "Order" ], place = plan[ "Place" ], uuids = cellUUID /@ new },
    <|
        plan,
        "Writes"  -> Append[
            plan[ "Writes" ],
            { "Insert", Sequence @@ If[ place === 0, { First[ order, None ], "Before" }, { order[[ place ]], "After" } ], new }
        ],
        "Order"   -> Join[ Take[ order, place ], uuids, Drop[ order, place ] ],
        "Place"   -> place + Length @ new,
        "Placed"  -> <| plan[ "Placed" ], Thread[ uuids -> plan[ "Anchor" ] ] |>,
        "Written" -> Join[ plan[ "Written" ], uuids ]
    |>
];

planInsert // endDefinition;


planRemove // beginDefinition;

planRemove[ plan_Association, uuid_String ] := With[ { position = First @ FirstPosition[ plan[ "Order" ], uuid ] },
    <|
        plan,
        "Writes" -> Append[ plan[ "Writes" ], { "Delete", { uuid } } ],
        "Order"  -> Delete[ plan[ "Order" ], position ],
        "Place"  -> plan[ "Place" ] - Boole[ position <= plan[ "Place" ] ]
    |>
];

planRemove // endDefinition;


(* The plan with the place that the attributes after and before of a tag name, if it has one of them. entry is the
   cell of the notebook that is placed (None for a new cell), which is taken out of the plan before. *)
planPlace // beginDefinition;

planPlace[ record_Association, cells_List, plan_Association, extra_Association, entry_ ] := Fold[
    Function[ { p, name },
        With[ { anchor = cells[[ cellPosition[ record, cells, extra @ name ] ]] },
            Which[
                entry =!= None && anchor[ "UUID" ] === entry[ "UUID" ],
                    toolError[
                        "`1` names itself as its place (`2`='`1`'). To change a cell where it is, leave `2` out; to \
move it, name another cell. Nothing was written.",
                        entry[ "ID" ], name
                    ],
                ! MemberQ[ p[ "Order" ], anchor[ "UUID" ] ],
                    toolError[
                        "`1` is not in the notebook where `2` names it: this call deletes or moves it. Nothing was written.",
                        extra @ name, name
                    ],
                name === "before",
                    <| p, "Place" -> First @ FirstPosition[ p[ "Order" ], anchor[ "UUID" ] ] - 1, "Anchor" -> None |>,
                True,
                    planAfter[ record, cells, p, anchor, entry === None || ! generatedCellQ @ entry[ "Cell" ] ]
            ]
        ]
    ],
    plan,
    Intersection[ Keys @ extra, { "after", "before" } ]
];

planPlace // endDefinition;


(* The plan with its place after a cell of the notebook: after the cell and what follows it there already, which is
   - its outputs (the generated cells right after it), so that a cell is not put between a cell and its outputs
     (outputs is False for a generated cell that is placed, which belongs right after the cell), and
   - the cells that this call has already placed after it, so that cells that name the same place keep the order of
     the text.
   After a section is after the last of its cells. *)
planAfter // beginDefinition;

planAfter[ record_Association, cells_List, plan_Association, cell_Association, outputs: True | False ] := With[
    {
        uuid    = Last @ Cases[ { cell[ "UUID" ], Sequence @@ Lookup[ Lookup[ cell, "Cells", { } ], "UUID" ] }, Alternatives @@ plan[ "Order" ] ],
        skipped = If[ outputs && ! sectionQ @ cell, outputEntries[ record, cell, cells ][[ All, "UUID" ]], { } ]
    },
    { position = First @ FirstPosition[ plan[ "Order" ], uuid ] },
    <|
        plan,
        "Place"  -> position + LengthWhile[ Drop[ plan[ "Order" ], position ], MemberQ[ skipped, # ] || plan[ "Placed", # ] === uuid & ],
        "Anchor" -> uuid
    |>
];

planAfter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluation*)

(* evaluate: true evaluates the Input and Code cells among the cells that a call wrote or named, in their order in the
   notebook, in the kernel of the evaluator tool, and replaces their outputs. Gives the text about each of them for
   the result. *)
evaluateCells // beginDefinition;

evaluateCells[ record_Association, uuids_List ] := With[
    { entries = Select[ readEntries[ record, Select[ notebookCells @ record, MemberQ[ uuids, #[ "UUID" ] ] & ], Infinity ], codeEntryQ ] },
    Which[
        entries === { },
            { },
        ! toolSelectedQ[ "WolframLanguageEvaluator" ],
            { "Nothing was evaluated: evaluate needs the Wolfram Language evaluator tool, which this chat does not have." },
        True,
            evaluateCell[ record, # ] & /@ entries
    ]
];

evaluateCells // endDefinition;


(* True for the entry of a code cell that is not excluded from chats *)
codeEntryQ // beginDefinition;
codeEntryQ[ entry_Association ] := MatchQ[ entry[ "Cell" ], Cell[ __, "Input" | "Code", ___ ] ] && ! chatExcludedQ @ entry[ "Cell" ];
codeEntryQ // endDefinition;


evaluationText // beginDefinition;
evaluationText[ { } ] := "Nothing was evaluated: the call wrote no Input or Code cell.";
evaluationText[ texts: { __String } ] := StringRiffle[ texts, "\n\n" ];
evaluationText // endDefinition;


(* The names of the symbols that code assigns at the top level of its statements: x in x = 1, x := 1, x[i_] := i and
   {x, y} = {1, 2}, also where several statements are separated by semicolons. CodeParser reads the code, so no
   symbol is made and nothing is evaluated.
   Not found: an assignment inside of another expression (Module, If, Do), a definition with a condition on its left
   side or by a function (SetAttributes, Options[f] = ...), up-values (f /: ..., ^=), and what is written in typeset
   boxes, which are read as a number here. *)
assignedSymbols // beginDefinition;

assignedSymbols[ code_String ] := Module[ { left },
    needsPackage[ "CodeParser`" ];
    Select[
        Cases[
            (* left stands for the left side of an assignment while the symbols of it are found *)
            Flatten @ ReplaceRepeated[
                Replace[
                    CodeParser`CodeParse @ StringReplace[ code, RegularExpression[ "(?s)" <> $rawBoxesTag ] -> "0" ],
                    { _[ _, statements_List, ___ ] :> statements, _ -> { } }
                ],
                {
                    CodeParser`CallNode[ CodeParser`LeafNode[ Symbol, "CompoundExpression", _ ], statements_List, _ ] :> statements,
                    CodeParser`CallNode[ CodeParser`LeafNode[ Symbol, "Set" | "SetDelayed", _ ], { side_, _ }, _ ] :> left @ side,
                    left[ CodeParser`CallNode[ CodeParser`LeafNode[ Symbol, "List", _ ], items_List, _ ] ] :> left /@ items,
                    left[ CodeParser`CallNode[ head_, _, _ ] ] :> left @ head,
                    left[ CodeParser`LeafNode[ Symbol, name_String, _ ] ] :> name
                }
            ],
            _String
        ],
        StringMatchQ[ (LetterCharacter | DigitCharacter | "$" | "`").. ]
    ]
];

assignedSymbols // endDefinition;


(* Those of the names that are symbols without a value in the kernel although a code cell of the notebook assigns
   them: <| name -> the id of the cell that defines it |>. The names are what the statements of the cell of entry
   gave back: results that still hold such a symbol were made without the definitions of the notebook.
   - A symbol of the system counts as defined, and so does any symbol with a value or a definition of some kind. No
     symbol is made to tell, and nothing is evaluated.
   - The notebook is only read if a name has nothing in the kernel: its other code cells, of which only those are
     read as text that have such a name as a token and an assignment.
   - The cell that defines a symbol is the nearest cell above that assigns it, else the first one below.
   Not seen: a symbol that the results do not show (a plot of a function without a definition is an empty plot).
   Known gap: a symbol that a result is meant to hold as it is (the variable of Solve) is taken for missing too if
   another cell assigns it and the kernel has no value for it. *)
undefinedSymbols // beginDefinition;

undefinedSymbols[ record_Association, entry_Association, names: { ___String } ] := Module[ { missing, cells, above, code },
    missing = Select[
        DeleteDuplicates @ Select[ names, StringMatchQ[ $$symbolName ] ],
        ! NameQ @ # || ! ToExpression[
            #,
            InputForm,
            Function[ symbol, Context @ symbol === "System`" || ValueQ[ symbol, Method -> "SymbolDefinitionsPresent" ], HoldAllComplete ]
        ] &
    ];
    If[ missing === { }, Return[ <| |>, Module ] ];
    cells = notebookCells[ record, "Input" | "Code" ];
    above = TakeWhile[ cells, #[ "UUID" ] =!= entry[ "UUID" ] & ];
    code  = Select[
        cellEntries[ record, Join[ Reverse @ above, Drop[ cells, UpTo[ Length @ above + 1 ] ] ] ],
        Function[ cell,
            codeEntryQ @ cell && With[ { tokens = Cases[ cell[ "Cell" ], _String, Infinity ] },
                MatchQ[ cell[ "Cell" ], Cell[ _String, ___ ] ] || IntersectingQ[ tokens, missing ] && IntersectingQ[ tokens, { "=", ":=" } ]
            ]
        ]
    ];
    KeyTake[
        Association @ Reverse @ Flatten[ Thread[ assignedSymbols @ cellBody @ cellText[ #[ "Cell" ], Infinity ] -> #[ "ID" ] ] & /@ code ],
        missing
    ]
];

undefinedSymbols // endDefinition;

$$symbolName = (LetterCharacter | "$") ~~ (LetterCharacter | DigitCharacter | "$" | "`")...;


(* What the result says about the symbols of undefinedSymbols for the cell with the id: which they are, the cells
   that define them, and how those are evaluated first. A call evaluates its cells in the order of the notebook
   (evaluateCells), so a defining cell that is below the cell is evaluated after it, which the text says. *)
undefinedText // beginDefinition;

undefinedText[ _String, <| |> ] := "";

undefinedText[ id_String, missing_Association ] := StringJoin[
    " Its result still has symbols that the kernel has no value for: ",
    StringRiffle[ KeyValueMap[ #1 <> " (" <> #2 <> " defines it)" &, missing ], ", " ],
    ". To evaluate those cells first, name them with this one in one call: ",
    "<cell id='" <> # <> "'/>" & /@ Append[ DeleteDuplicates @ Values @ missing, id ],
    ". Cells are evaluated in the order of the notebook, whatever the order of the tags is: a defining cell that is ",
    "below this one only counts for the next call."
];

undefinedText // endDefinition;


(* Evaluates a cell as the front end does (evaluateToCells), and replaces its outputs (outputEntries) by the cells
   that the evaluation makes: an Output cell for each statement that gives something, whatever that is (also a
   statement that is its own result, Sin[x], a list of numbers), and the Print, Message and Echo cells. Unless the
   evaluator is the user's session, the new Output cells also have the style "EvaluationUnmatched", the front end's
   graying of an output that its input did not give in that session. A new Output cell has the label of the Output
   cell that it replaces if the cell has as many as before, and Print and Message cells are labeled after the label of
   the cell, as the front end labels them.
   The outputs stay as they are
   - if the evaluation was stopped (it ran out of time), or a sandboxed evaluator gave an output that is not plain
     data (see evaluateToCells, which leaves out its other cells that are not plain data),
   - if the evaluator is the user's session, which only has the definitions that the user has evaluated, and what
     the statements gave still holds a symbol that a cell of the notebook defines and the kernel has no value for
     (undefinedSymbols). The text then says once for the cell which cells to evaluate first. A sandboxed evaluator
     never has the notebook's definitions, and what it gives is written.
   Known gap: the statements have no In and Out line, so % is not the output before. *)
evaluateCell // beginDefinition;

evaluateCell[ record_Association, entry_Association ] := Module[
    { id, outputs, result, cells, missing, labels, new },
    id      = entry[ "ID" ];
    outputs = outputEntries[ record, entry ];
    If[ lockedEntries[ record, outputs, outputs[[ All, "ID" ]] ] =!= { },
        Return[ id <> " was not evaluated: an output of it is locked in the notebook (not deletable), so it can't be replaced.", Module ]
    ];
    result  = evaluateToCells @ cellCode @ entry;
    cells   = If[ FailureQ @ result, { }, result[ "Cells" ] ];
    missing = If[ useSessionQ[ ] && ! FailureQ @ result,
        undefinedSymbols[ record, entry, Cases[ Cases[ cells, Cell[ boxes_, "Output", ___ ] :> boxes ], _String, Infinity ] ],
        <| |>
    ];
    If[ FailureQ @ result || missing =!= <| |>,
        Return[
            StringJoin[
                id,
                If[ FailureQ @ result,
                    "'s outputs are as they were. " <>
                        Replace[ failureMessage[ result, "Cell " <> id ], "" -> "The evaluator gave no result." ],
                    " was evaluated, but its outputs are as they were."
                ],
                undefinedText[ id, missing ],
                notWrittenText @ cells
            ],
            Module
        ]
    ];
    labels = Cases[ #, HoldPattern[ CellLabel -> _String ] ] & /@ Cases[ outputs[[ All, "Cell" ]], Cell[ __, "Output", ___ ] ];
    new    = newOutputCells[
        cells,
        If[ Length @ labels === Count[ cells, Cell[ _, "Output", ___ ] ], labels, { } ],
        Cases[ entry[ "Cell" ], HoldPattern[ CellLabel -> label_String ] :> CellLabel -> "During evaluation of " <> label ]
    ];
    applyWrites[
        record,
        Join[
            If[ outputs === { }, { }, { { "Delete", outputs[[ All, "UUID" ]] } } ],
            If[ new === { }, { }, { { "Insert", entry[ "UUID" ], "After", new } } ]
        ],
        { }
    ];
    StringJoin[
        "Evaluated ", id,
        If[ new === { },
            ": it gives no output.",
            ". Its output:\n" <> shownCells[
                readEntries[ record, Select[ notebookCells @ record, MemberQ[ cellUUID /@ new, #[ "UUID" ] ] & ], $cellLength ],
                0
            ]
        ],
        leftOutText @ result[ "Left" ]
    ]
];

evaluateCell // endDefinition;


(* The cells of an evaluation as they are written: Output cells get the labels of the outputs that they replace (one
   list of options for each, or none) and "EvaluationUnmatched" unless the evaluator is the user's session, Print and
   Message cells get the label after the label of the input (printLabel), and each cell gets an ExpressionUUID. *)
newOutputCells // beginDefinition;

newOutputCells[ cells_List, labels_List, printLabel_List ] := Module[ { count = 0 },
    Replace[
        cells,
        {
            Cell[ content_, "Output", options___ ] :> Cell[
                content,
                "Output",
                Sequence @@ If[ useSessionQ[ ], { }, { "EvaluationUnmatched" } ],
                Sequence @@ If[ labels === { }, { }, labels[[ ++count ]] ],
                options,
                ExpressionUUID -> CreateUUID[ ]
            ],
            Cell[ content_, style: "Print" | "Message", options___ ] :>
                Cell[ content, style, options, Sequence @@ printLabel, ExpressionUUID -> CreateUUID[ ] ],
            Cell[ content_, options___ ] :>
                Cell[ content, options, ExpressionUUID -> CreateUUID[ ] ]
        },
        { 1 }
    ]
];

newOutputCells // endDefinition;


(* What the result says about the Print, Message and Echo cells of an evaluation whose outputs stay as they were (see
   undefinedSymbols): their text, which is not written into the notebook, as much as fits into $readBudget *)
notWrittenText // beginDefinition;

notWrittenText[ cells_List ] := Replace[
    StringRiffle[ cellText[ #, $cellLength ] & /@ DeleteCases[ cells, Cell[ _, "Output", ___ ] ], "\n\n" ],
    {
        "" -> "",
        text_String :> StringJoin[
            "\nIt made these cells, which are not written:\n",
            If[ StringLength @ text > $readBudget, StringTake[ text, $readBudget ] <> "\[Ellipsis]", text ]
        ]
    }
];

notWrittenText // endDefinition;


(* What the result says about the cells of a sandboxed evaluator that evaluateToCells left out *)
leftOutText // beginDefinition;
leftOutText[ { } ] := "";
leftOutText[ styles: { __String } ] := StringJoin[
    "\n",
    If[ Length @ styles === 1, "1 cell that it made was", ToString @ Length @ styles <> " cells that it made were" ],
    " left out (",
    StringRiffle[ styles, ", " ],
    "): the evaluator runs in a sandbox, and only cells that are plain data are written."
];
leftOutText // endDefinition;


(* The outputs of a cell: the generated cells right after it among the cells of the notebook, which are read one at a
   time. A cell that the user excluded from chats is not replaced, so the outputs end before it. *)
outputEntries // beginDefinition;

outputEntries[ record_Association, entry_Association ] := outputEntries[ record, entry, notebookCells @ record ];

outputEntries[ record_Association, entry_Association, cells_List ] := Module[ { outputs, next },
    outputs = { };
    Do[
        next = First @ cellEntries[ record, { cell } ];
        If[ generatedCellQ @ next[ "Cell" ] && ! chatExcludedQ @ next[ "Cell" ], AppendTo[ outputs, next ], Break[ ] ],
        { cell, Drop[ cells, First @ FirstPosition[ cells[[ All, "UUID" ]], entry[ "UUID" ] ] ] }
    ];
    outputs
];

outputEntries // endDefinition;


(* The code of a cell as the evaluator takes it: the body of the cell, with each box that it holds as an expression
   URI of the box, which the evaluator reads as the expression that the box stands for. Known gap: a box that reading
   did not record stays a tag, which is no code. *)
cellCode // beginDefinition;

cellCode[ entry_Association ] := StringReplace[
    entry[ "Body" ],
    RegularExpression[ "(?s)" <> $rawBoxesTag ] :> Replace[
        Lookup[ Lookup[ $cellOriginals, entry[ "ID" ], <| |> ], "$1", None ],
        { None :> "$0", boxes_ :> MakeExpressionURI[ "expression", "boxes", RawBoxes @ boxes ] }
    ]
];

cellCode // endDefinition;


(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Showing the Edits*)

(* The user is shown the edits of the tools as changes in the notebook, which they accept or reject. The model has no
   tool for this: models forgot to call one, and the call cost a request.
   - Right after each tool call of a chat (toolEvaluation in SendChat.wl), the edits of a snapshot of an open notebook
     are shown in the notebook, cell by cell (showToolCallEdits, showInPlace), so that the user can review them while
     the chat goes on. The next call for the notebook tells the model what the user rejected meanwhile
     (reportUserChanges).
   - At the end of each turn (EvaluateChatInput, also after a stop, and chatEvaluateHeadless), the edits of the other
     snapshots (files and new notebooks) are shown, and of any that was not shown yet. A notebook that the turn showed
     changes in gets CellDiff's toolbar with Accept All and Reject All then (finishShownDiffs).
   A snapshot that is shown is closed. A turn without edits only compares $snapshots and $shownDiffs, which are empty
   in every chat without the tools. *)
showChatEdits // beginDefinition;

showChatEdits[ ] := (
    If[ $snapshots =!= <| |>, Scan[ catchAlways @ showEdits @ # &, Keys @ Select[ chatSnapshots[ ], #[ "Edits" ] =!= None & ] ] ];
    If[ $shownDiffs =!= <| |>, finishShownDiffs[ ] ];
);

showChatEdits // endDefinition;


showToolCallEdits // beginDefinition;

showToolCallEdits[ ] := If[ $snapshots =!= <| |> && ! $stagedEdits,
    Scan[
        catchAlways @ showEdits @ # &,
        Keys @ Select[ chatSnapshots[ ], #[ "Edits" ] =!= None && MatchQ[ #[ "Source" ], _NotebookObject ] & ]
    ]
];

showToolCallEdits // endDefinition;


(* Shows the edits of a snapshot, then closes it (the front end deletes its file): an open notebook shows them in place
   (showInPlace), a source file is opened and shown as a comparison against the snapshot, and a new notebook is shown
   as it is. The cells that then show a change are what the user accepts or rejects.
   - A notebook that the user closed, or excluded from chats, since the snapshot was made is not shown: the snapshot
     is closed, and its edits are discarded. (The comparison of a closed notebook would fail at every later turn, or
     be shown in an open copy of its file, see notebookFrontEnd "Open" (GH#1968). So a notebook that was closed and
     opened again, or reverted, is not shown the edits either: it has another window.)
   - So is a source file that is no longer found (deleted, moved or renamed), and a message says so. Known edge case:
     a file on a share that can't be reached at the end of the turn is taken for gone, and its edits are discarded.
   - If the edits can't be shown otherwise, a message says so. The snapshot of an open notebook is closed all the same,
     which discards them: it stands for the notebook under the notebook's id, and its show would fail again after each
     later call (known gap: the model is not told). The snapshot of a file or a new notebook stays open. Known edge
     case: later calls of the chat then read and edit it (calls without notebook go to it if it is the chat's only
     snapshot), and the end of each turn tries to show it again, which repeats the message. *)
showEdits // beginDefinition;

showEdits[ handle_String ] := Module[ { record, source, open, result },
    record = $snapshots @ handle;
    source = record[ "Source" ];
    If[ Replace[
            source,
            {
                nb_NotebookObject :> ! TrueQ @ notebookFrontEnd[ "Open", nb ] || TrueQ @ notebookFrontEnd[ "Excluded", nb ],
                file_String :> excludedFileQ @ file,
                _ -> False
            }
        ],
        Return[ closeSnapshot @ handle, Module ]
    ];
    If[ StringQ @ source && ! FileExistsQ @ source,
        messagePrint[ "ShowEditsFailed", inlineText @ record[ "Title" ], "the file " <> source <> " was not found, so they were discarded." ];
        Return[ closeSnapshot @ handle, Module ]
    ];
    open   = MatchQ[ source, _NotebookObject ];
    result = Catch[
        Which[
            open,
                (* also if the show fails with an internal error or is aborted: *)
                WithCleanup[ showInPlace @ record, closeSnapshot @ handle ],
            source === None,
                notebookFrontEnd[ "ShowDiff", None, withRecord[ record, comparedNotebook ] ],
            True,
                (* a file of which the changed cells alone do not do is compared whole: *)
                Replace[
                    notebookFrontEnd[ "ShowDiff", source, record[ "Notebook" ], record[ "Edits" ] ],
                    Failure[ "InvalidSnapshot", _ ] :> notebookFrontEnd[ "ShowDiff", source, withRecord[ record, comparedNotebook ] ]
                ]
        ],
        $toolErrorTag,
        Failure[ "NotebookToolError", <| "MessageTemplate" -> #1 |> ] &
    ];
    If[ FailureQ @ result,
        messagePrint[
            "ShowEditsFailed",
            inlineText @ record[ "Title" ],
            Replace[ failureMessage @ result, "" -> "the comparison failed." ] <> If[ open, " They were discarded.", "" ]
        ],
        If[ ! open, closeSnapshot @ handle ]
    ]
];

showEdits // endDefinition;


(* What a file or a new notebook is compared against: the cells of the snapshot in their order, as a Notebook
   expression whose cells have their ExpressionUUIDs.
   Known gaps: the expression has no cell groups, so a comparison that rewrites the whole notebook (CellDiff does that
   for moved cells, or if most cells changed) leaves closed groups open. A cell of a file that only moved is not shown
   as a change. *)
comparedNotebook // beginDefinition;

comparedNotebook[ record_Association ] :=
    Notebook[ withUUID[ #[ "Cell" ], #[ "UUID" ] ] & /@ cellEntries[ record, notebookCells @ record ] ];

comparedNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*showInPlace*)

(* Shows the edits of a snapshot of an open notebook in the notebook (showDiffInPlace), once what the user did with the
   changes that it shows already is taken in (userChanges), and records what the chat's turn has shown in it *)
showInPlace // beginDefinition;

showInPlace[ record_Association ] := With[ { key = { record[ "Chat" ], record[ "Source" ] } },
    userChanges @ key;
    Replace[
        notebookFrontEnd[
            "ShowDiff",
            record[ "Source" ],
            record[ "Notebook" ],
            record[ "Edits" ],
            record[ "Start" ],
            Lookup[ $shownDiffs, Key @ key, <| |> ]
        ],
        shown_Association :> With[ { rest = KeyDrop[ $shownDiffs, { key } ] },
            $shownDiffs = Append[ Take[ rest, -Min[ Length @ rest, $maxCellTables - 1 ] ], key -> shown ]
        ]
    ]
];

showInPlace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*userChanges*)

(* What the user did with the changes that the chat's turn shows in an open notebook since they were shown. A cell that
   shows a change and is gone was accepted or rejected with its own controls (they write a cell with another
   ExpressionUUID in its place), edited, or deleted. The cell in its place, if there is one, is found by aligning the
   ExpressionUUIDs of the notebook's cells with those after the last show (replacedCells), and compared with what was
   shown (resolution). It gets the model's id of the cell, so that the ids that the model knows stay good
   (remapCellIDs). What the model should know (all but accepted changes) is kept for the next result of a tool for the
   notebook (reportUserChanges), and the model reads those cells again before it replaces their content. A cell in
   the place of one that showed a change that still shows a change (the user resolved some of its changes, with the
   controls of each change) is followed under its ExpressionUUID, as what it shows now.
   A cell that the user types into keeps its ExpressionUUID and still shows the change: it is an edit if its live side
   no longer reads as what was shown (shown cells are read for that each time), and it is followed as what it shows now.
   Generated cells (outputs) are not read for that: the tools don't replace their content, and dynamic content (an
   Animate, a Dynamic) changes without the user.
   Known edge case: a cell whose place can't be told (the user also added or deleted cells right next to it) is taken
   for deleted. *)
userChanges // beginDefinition;

userChanges[ key: { _, nb_NotebookObject } ] := Module[ { shown, objects, gone, kept, places, read, now, typed, changes, still },
    shown = Lookup[ $shownDiffs, Key @ key, <| |> ];
    If[ Lookup[ shown, "Cells", <| |> ] === <| |>, Return[ Null, Module ] ];
    objects = Association @ cellsByUUID @ notebookFrontEnd[ "Cells", nb ];
    gone    = Select[ Keys @ shown[ "Cells" ], ! KeyExistsQ[ objects, # ] & ];
    kept    = Select[
        Keys @ shown[ "Cells" ],
        KeyExistsQ[ objects, # ] && shown[ "Cells", #, "Kind" ] =!= "Deleted" && ! generatedCellQ @ shown[ "Cells", #, "Cell" ] &
    ];
    places  = If[ gone === { }, <| |>, KeyTake[ replacedCells[ shown[ "Order" ], Keys @ objects ], gone ] ];
    read    = Join[ Values @ places, kept ];
    now     = If[ read === { }, <| |>, AssociationThread[ read -> notebookFrontEnd[ "Read", nb, Lookup[ objects, read ] ] ] ];
    typed   = Select[ kept, ! sameCellQ[ now @ #, shown[ "Cells", #, "Cell" ] ] & ];
    If[ gone === { } && typed === { }, Return[ $shownDiffs[[ Key @ key, "Order" ]] = Keys @ objects; Null, Module ] ];
    changes = Join[
        Function[ uuid,
            With[ { entry = shown[ "Cells", uuid ], new = Lookup[ places, uuid, None ] },
                <| entry, "UUID" -> uuid, "New" -> new, "Resolution" -> resolution[ entry, Lookup[ now, new, None ] ] |>
            ]
        ] /@ gone,
        <| shown[ "Cells", # ], "UUID" -> #, "New" -> #, "Resolution" -> "Edited" |> & /@ typed
    ];
    still = Select[ changes, StringQ @ #[ "New" ] && #[ "New" ] =!= #[ "UUID" ] && MemberQ[ cellTags @ now @ #[ "New" ], $diffTag ] & ];
    remapCellIDs[ key, changes ];
    $shownDiffs[ key ] = <|
        shown,
        "Cells" -> Join[
            KeyDrop[ shown[ "Cells" ], gone ],
            Association[ #[ "New" ] -> <| KeyTake[ #, { "Kind", "Of" } ], "Cell" -> now @ #[ "New" ], "Partly" -> True |> & /@ still ],
            Association[ # -> <| shown[ "Cells", # ], "Cell" -> now @ # |> & /@ typed ]
        ],
        "Order" -> Keys @ objects,
        "Note"  -> StringRiffle[ DeleteCases[ { Lookup[ shown, "Note", "" ], userChangesText[ key, changes ] }, "" ], "\n\n" ]
    |>;
];

userChanges // endDefinition;


(* The cells that took the places of others: old ExpressionUUID -> new one, where the alignment of the two lists
   (SequenceAlignment) gives runs of the same length that differ *)
replacedCells // beginDefinition;

replacedCells[ old_List, new_List ] :=Association @ Cases[
    SequenceAlignment[ old, new ],
    { a_List, b_List } /; Length @ a === Length @ b :> Thread[ a -> b ]
];

replacedCells // endDefinition;


(* What the user did with a cell that showed a change ("Kind"), from the cell now in its place (None for none):
   "Accepted", "Rejected", "Edited" or "Deleted" (a changed cell that is gone). The front end's own controls of a cell
   that shows an insertion or a deletion leave an empty cell when the user rejects the insertion or accepts the
   deletion (CellDiff's Reject All and Accept All delete such cells); a gone cell is taken for the same. A cell that the
   user resolved some of the changes of before ("Partly", see userChanges) keeps those when they reject the rest, so
   that counts as an edit. *)
resolution // beginDefinition;

resolution[ entry_Association, None ] :=
    Replace[ entry[ "Kind" ], { "Changed" -> "Deleted", "Inserted" -> "Rejected", "Deleted" -> "Accepted" } ];

resolution[ entry_Association, now_Cell ] := Which[
    emptyCellQ @ now && entry[ "Kind" ] === "Inserted", "Rejected",
    emptyCellQ @ now && entry[ "Kind" ] === "Deleted", "Accepted",
    sameCellQ[ now, liveCell @ entry[ "Cell" ] ], "Accepted",
    sameCellQ[ now, cellDiff[ "$rejectedCell" ][ entry[ "Cell" ] ] ], If[ TrueQ @ entry[ "Partly" ], "Edited", "Rejected" ],
    True, "Edited"
];

resolution // endDefinition;


emptyCellQ // beginDefinition;
emptyCellQ[ cell_Cell ] := MatchQ[ First @ cell, "" | (TextData | BoxData)[ "" | { } ] ];
emptyCellQ // endDefinition;


(* Whether two cells read the same, apart from what shows a change, cell tags, what changes when a cell is written,
   and the order of their options *)
sameCellQ // beginDefinition;
sameCellQ[ a_Cell, b_Cell ] := comparedCell @ a === comparedCell @ b;
sameCellQ // endDefinition;


comparedCell // beginDefinition;

comparedCell[ cell_Cell ] := Replace[
    cellDiff[ "withoutTags" ][ liveCell @ cell ],
    Cell[ content_, rest___ ] :> Cell[ content, Sequence @@ Cases[ { rest }, _String ], Sequence @@ Sort @ Cases[ { rest }, _Rule | _RuleDelayed ] ]
];

comparedCell // endDefinition;


(* Gives the cell in the place of a cell that showed a change the id of that cell, unless it is the empty cell that a
   rejected insertion or an accepted deletion leaves (resolution), or the cell showed the deletion of a cell that is
   elsewhere now (a move, or a change shown as a deletion and an insertion). The ids of cells that the user did not
   accept are no longer seen, and what reading recorded for them is dropped (withCellTable): their content is read
   again before it is replaced. *)
remapCellIDs // beginDefinition;

remapCellIDs[ key_List, changes_List ] := Module[ { table, mapped },
    table = Lookup[ $cellTables, Key @ key, None ];
    If[ ! AssociationQ @ table, Return[ Null, Module ] ];
    mapped = Select[
        changes,
        And[
            StringQ @ #[ "New" ],
            KeyExistsQ[ table[ "IDs" ], #[ "UUID" ] ],
            Replace[ { #[ "Kind" ], #[ "Resolution" ] }, {
                { "Inserted", "Rejected" } | { "Deleted", "Accepted" } -> False,
                { "Deleted", _ } :> #[ "Of" ] === #[ "UUID" ],
                _ -> True
            } ]
        ] &
    ];
    With[ { ids = table[ "IDs" ][ #[ "Of" ] ] & /@ Select[ changes, #[ "Resolution" ] =!= "Accepted" && KeyExistsQ[ table[ "IDs" ], #[ "Of" ] ] & ] },
        $cellTables[ key ] = <|
            table,
            "IDs"       -> Join[ table[ "IDs" ], Association[ #[ "New" ] -> table[ "IDs", #[ "UUID" ] ] & /@ mapped ] ],
            "Seen"      -> Complement[ table[ "Seen" ], ids ],
            "Originals" -> KeyDrop[ table[ "Originals" ], ids ]
        |>
    ]
];

remapCellIDs // endDefinition;


(* What the model is told about changes of the user, by the ids of the cells (after remapCellIDs) *)
userChangesText // beginDefinition;

userChangesText[ key_List, changes_List ] := Module[ { id, rejected, other },
    id = Replace[
        Lookup[ Lookup[ Lookup[ $cellTables, Key @ key, <| |> ], "IDs", <| |> ], #, "a cell" ],
        section_ /; ! StringMatchQ[ section, "a cell" | ("c" ~~ DigitCharacter..) ] :> "a line of " <> section
    ] &;
    rejected = Function[ change,
        Replace[ change, {
            KeyValuePattern @ { "Kind" -> "Changed" } :> "the change of " <> id @ change[ "Of" ],
            KeyValuePattern @ { "Kind" -> "Inserted" } :> "the insertion of " <> id @ change[ "Of" ] <> " (it is gone)",
            KeyValuePattern @ { "Kind" -> "Deleted", "Of" -> change[ "UUID" ] } :> "the deletion of " <> id @ change[ "Of" ] <> " (it is back)",
            _ :> "the removal of " <> id @ change[ "Of" ] <> " from its old place (the old cell is back as " <> cellID[ key, change[ "New" ] ] <> ")"
        } ]
    ] /@ Select[ changes, #[ "Resolution" ] === "Rejected" & ];
    other = Function[ change,
        If[ change[ "Resolution" ] === "Deleted", id @ change[ "Of" ] <> " (deleted)", id @ change[ "Of" ] ]
    ] /@ Select[ changes, MatchQ[ #[ "Resolution" ], "Edited" | "Deleted" ] & ];
    StringRiffle[
        {
            If[ rejected === { },
                Nothing,
                StringJoin[
                    "The user rejected these changes that your calls made: ",
                    StringRiffle[ DeleteDuplicates @ rejected, "; " ],
                    ". Those cells are as they were before. Don't make these changes again unless the user asks for them."
                ]
            ],
            If[ other === { },
                Nothing,
                "The user changed cells that showed your changes: " <> StringRiffle[ DeleteDuplicates @ other, ", " ] <>
                    ". Read them again before you change them."
            ]
        },
        " "
    ]
];

userChangesText // endDefinition;


(* Takes in what the user did with the changes shown in an open notebook that a tool works on (userChanges), and puts
   what the model should know into the tool's result (toolResult), with the notebook's id *)
reportUserChanges // beginDefinition;

reportUserChanges[ nb_NotebookObject, id_String ] := With[ { key = { currentChat[ ], nb } },
    If[ KeyExistsQ[ $shownDiffs, key ],
        userChanges @ key;
        If[ Lookup[ $shownDiffs[ key ], "Note", "" ] =!= "",
            $userChangesNote = StringRiffle[ DeleteCases[ { $userChangesNote, "Notebook " <> id <> ": " <> $shownDiffs[ key, "Note" ] }, "" ], "\n\n" ];
            $shownDiffs[[ Key @ key, "Note" ]] = ""
        ]
    ]
];

reportUserChanges // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*finishShownDiffs*)

(* At the end of the turn, the notebooks that the chat's turn showed changes in get CellDiff's toolbar (finishShownDiff),
   and what was shown is forgotten, once what the user did with it since the last show is taken in (userChanges), so
   that the ids of those cells stay good in the next turn. The model is not told what the user did after the last
   result, or does after the turn, since its turn has ended. *)
finishShownDiffs // beginDefinition;

finishShownDiffs[ ] := With[ { chat = currentChat[ ] },
    KeyValueMap[
        Function[ { key, shown },
            If[ First @ key === chat,
                If[ TrueQ @ notebookFrontEnd[ "Open", Last @ key ],
                    catchAlways[
                        userChanges @ key;
                        notebookFrontEnd[ "FinishDiff", Last @ key, Lookup[ shown, "Options", None ] ]
                    ]
                ];
                KeyDropFrom[ $shownDiffs, { key } ]
            ]
        ],
        $shownDiffs
    ];
];

finishShownDiffs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CloseNotebook*)
closeNotebook // beginDefinition;

closeNotebook[ args_Association ] := With[ { handle = resolveNotebook[ args[ "notebook" ], False ] },
    closeSnapshot @ handle;
    "Closed " <> handle <> "; its edits were discarded."
];

closeNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Call Labels*)

(* The labels of the tools' calls (see Tools/ToolCallLabels.wl), with the title of the notebook that the call works on:
   "Opening <title>" for OpenNotebook, "Closing <title>" for CloseNotebook, "Reading <title>" for GetOutline,
   NotebookReader and a ReadCells call for the selection, and "Reading cells in <title>" for other ReadCells calls.
   Without a title, they're the tools' default labels (e.g. for OpenNotebook without a notebook, which opens a new
   one). Known edge case: a long title isn't shortened.

   The title is found in what's open now, which is only the notebook that the call works on while the call is in
   progress: a finished call (with a "Result") keeps the labels that were made when its tool was evaluated
   (runToolCallLabels), and one that has none (e.g. a chat from an earlier session that is shown again) has the
   default labels. *)
notebookToolCallLabels // beginDefinition;

notebookToolCallLabels[ name_String ] := Function[ info, notebookToolCallLabels[ name, info ] ];

notebookToolCallLabels[ _String, KeyValuePattern[ "Result" -> _ ] ] :=
    None;

(* A ReadCells call for the selection reads the user's notebook, as NotebookReader does: *)
notebookToolCallLabels[
    "ReadCells",
    info: KeyValuePattern[ "Parameters" -> KeyValuePattern[ "cells" -> _? selectionReadQ ] ]
] := notebookToolCallLabels[ "NotebookReader", info ];

notebookToolCallLabels[ name_String, info_Association ] :=
    Replace[
        notebookToolCallTitle[
            name,
            labelArgument @ Lookup[ Replace[ Lookup[ info, "Parameters" ], Except[ _Association ] -> <| |> ], "notebook" ]
        ],
        {
            title_String :> templatedToolCallLabels[ $notebookToolLabelTemplates @ name, title ],
            _ -> None
        }
    ];

notebookToolCallLabels // endDefinition;


(* The names of the label templates (see templatedToolCallLabels), e.g. "Open" for "Opening `1`" and "Opened `1`": *)
$notebookToolLabelTemplates = <|
    "CloseNotebook"  -> "Close",
    "GetOutline"     -> "Read",
    "NotebookReader" -> "Read",
    "OpenNotebook"   -> "Open",
    "ReadCells"      -> "ReadCells"
|>;


(* The notebook argument as resolveNotebook takes it: a clean name, or Missing when it's left out or blank (the Simple
   tool method gives "" for a parameter without a value) *)
labelArgument // beginDefinition;
labelArgument[ name_String ] := With[ { clean = cleanName @ name }, If[ clean === "", Missing[ "NoInput" ], clean ] ];
labelArgument[ _ ] := Missing[ "NoInput" ];
labelArgument // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookToolCallTitle*)

(* The title of the notebook that a call works on, or None. NotebookReader reads the user's notebook. The others work
   on what resolveNotebook finds for their notebook argument (CloseNotebook only takes a snapshot), whose title is that
   of its source for a snapshot. OpenNotebook without a notebook opens a new one, which has no title yet. Finding it
   takes a few front end calls (e.g. listing the notebooks: about 6-8 ms with 3 notebooks open, 30-65 ms with 30, and
   twice that for a file that isn't open; during a chat they wait behind the front end's rendering, about 40-90 ms),
   once for each call, right before its tool is evaluated (runToolCallLabels).
   An internal failure gives no title, and doesn't silence the messages of later failures in the chat (catchQuiet). *)
notebookToolCallTitle // beginDefinition;

notebookToolCallTitle[ "NotebookReader", _ ] :=
    Replace[ userNotebook[ ], { nbo_NotebookObject :> notebookWindowTitle @ nbo, _ -> None } ];

notebookToolCallTitle[ "OpenNotebook", _Missing ] :=
    None;

notebookToolCallTitle[ name_String, argument_ ] :=
    Replace[
        catchQuiet @ Catch[ resolveNotebook[ argument, name =!= "CloseNotebook" ], $toolErrorTag, None & ],
        {
            handle_String :> labelTitle @ $snapshots[ handle, "Title" ],
            KeyValuePattern[ "Title" -> title_ ] :> labelTitle @ title,
            _ -> None
        }
    ];

notebookToolCallTitle // endDefinition;


notebookWindowTitle // beginDefinition;
notebookWindowTitle[ nbo_NotebookObject ] := labelTitle @ Quiet @ AbsoluteCurrentValue[ nbo, WindowTitle ];
notebookWindowTitle // endDefinition;


labelTitle // beginDefinition;
labelTitle[ title_String ] := If[ StringTrim @ title === "", None, title ];
labelTitle[ _ ] := None;
labelTitle // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Front Ends Without Snapshots*)

(* Shares this file's private context, and adds definitions to some of its functions *)
Get[ "Wolfram`Chatbook`Tools`StagedNotebookEdits`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
