(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)
VerificationTest[
    Needs[ "Wolfram`ChatbookTests`", FileNameJoin @ { DirectoryName @ $TestFileName, "Common.wl" } ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "GetDefinitions"
]

VerificationTest[
    Needs[ "Wolfram`Chatbook`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "LoadContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* Tests for the notebook editing tools (Tools/NotebookTools.wl, registered in Tools/DefaultToolDefinitions/NotebookTools.wl).
   The tools are called through their LLMTools, on a made-up front end: what the tools do with a notebook goes through
   notebookFrontEnd, which the tests replace. Cells are converted for real, and writing code needs a front end to
   tokenize it, so the tests run under UsingFrontEnd. The tests at the end run the real front end operations on a
   hidden copy of a notebook (no released front end makes snapshots yet); the ones that show a comparison are skipped
   before 16.0 (nbtShowsDiffQ). The tools' state and the stores that reading writes to are Blocked in every test that
   changes them, so that nothing is left for other test files (CI runs them all in one kernel). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* CI runs every test file in one kernel and one context: these helpers are only defined here *)
    ClearAll[
        nbt, nbtFE, nbtList, nbtWrite, nbtWithFE, nbtCells, nbtStyles, nbtChat, nbtEvaluator, nbtRespond, nbtEdit,
        nbtWriteCells, nbtEditCell, nbtShow, nbtRealFE, nbtShowsDiffQ, nbtContents, nbtResolveAll, nbtNoCell
    ];

    $nbtNames = {
        "ListNotebooks", "OpenNotebook", "GetOutline", "ReadCells", "SearchNotebook", "EditInCell", "WriteCells",
        "CloseNotebook"
    };
    $nbtTools = AssociationMap[ Wolfram`Chatbook`$DefaultTools, $nbtNames ];

    (* What a tool gives the model: its result, or the text of its error *)
    nbt[ name_String, args_Association ] := Replace[ $nbtTools[ name ][ args ], KeyValuePattern[ "String" -> text_String ] :> text ];
    nbt[ name_String ] := nbt[ name, <| |> ];

    (* The result of an editing tool without the line about the snapshot that the first edit of a notebook opens
       (NotebookTools-SnapshotAtFirstEdit has it) *)
    nbtEdit[ name_String, args_Association ] := StringDelete[
        nbt[ name, args ],
        StartOfString ~~ "Opened s" ~~ DigitCharacter.. ~~ " (" ~~ Shortest[ __ ] ~~ "), a snapshot of the notebook.\n\n"
    ];
    nbtWriteCells[ cells_String, more___Rule ] := nbtEdit[ "WriteCells", <| "cells" -> cells, more |> ];
    nbtEditCell[ cell_String, edits_, more___Rule ] := nbtEdit[
        "EditInCell",
        <| "cell" -> cell, "edits" -> (<| "oldText" -> First @ #, "newText" -> Last @ # |> & /@ Flatten @ { edits }), more |>
    ];

    (* Shows the edits of the chat's snapshots, as the end of a turn does, and gives the handles of the snapshots that
       are still open *)
    nbtShow[ ] := (Wolfram`Chatbook`Common`showChatEdits[ ]; Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots);

    (* The user's notebook: cells with the ExpressionUUIDs u1, u2, ... *)
    $nbtSource = NotebookObject[ "abcdef11-0000-4000-8000-000000000001" ];
    $nbtOther  = NotebookObject[ "12345678-0000-4000-8000-000000000002" ];
    $nbtBold   = StyleBox[ "simple", FontWeight -> "Bold" ];
    $nbtLink   = ButtonBox[ "the docs", BaseStyle -> "Hyperlink", ButtonData -> { URL[ "https://www.wolfram.com" ], None } ];
    $nbtCode   = RowBox @ { "H", "=", RowBox @ { FractionBox[ SuperscriptBox[ "p", "2" ], RowBox @ { "2", " ", "m" } ], "-", "g" } };

    $nbtSourceCells = {
        { "u1", Cell[ "Hamiltonian Mechanics", "Title" ] },
        { "u2", Cell[ TextData @ { "The ", $nbtBold, " pendulum, see ", $nbtLink, "." }, "Text", CellTags -> "intro" ] },
        { "u3", Cell[ BoxData @ $nbtCode, "Input", CellLabel -> "In[1]:=" ] },
        { "u4", Cell[ BoxData @ "42", "Output", CellLabel -> "Out[1]=" ] },
        { "u5", Cell[ "Equations of motion", "Section" ] },
        { "u6", Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "Input" ] }
    };

    $nbtListed = {
        <| "NotebookObject" -> $nbtSource, "ID" -> "abcdef11", "Title" -> "Hamiltonian Mechanics", "File" -> "/tmp/Hamiltonian.nb", "Modified" -> True |>,
        <| "NotebookObject" -> $nbtOther, "ID" -> "12345678", "Title" -> "Other", "File" -> None, "Modified" -> False |>
    };

    (* A made-up front end. A notebook is a list of { uuid, cell }: the user's notebooks are in $nbtSources, and the
       snapshots in $nbtNotebooks. A snapshot has the cells that its source has when it is made, with the same uuids.
       A cell that is written has its ExpressionUUID as an option. A cell is locked by its own options. *)
    nbtFE[ "Snapshot", "fail" ] := $Failed;
    nbtFE[ "Snapshot", source_ ] := With[ { nb = NotebookObject[ "snapshot-" <> ToString[ ++$nbtCount ] ] },
        $nbtNotebooks[ nb ] = Lookup[ $nbtSources, Key @ source, { } ];
        nb
    ];
    nbtFE[ "Excluded", _ ] := $nbtExcluded;
    nbtFE[ "Open", nb_ ] := nb =!= $nbtClosedSource;
    nbtFE[ "Type", _ ] := $nbtType;
    nbtFE[ "StylesAndTags", nb_, cells_List ] := Transpose[ Wolfram`Chatbook`Common`cellStyleAndTags /@ nbtFE[ "Read", nb, cells ] ];
    nbtList[ nb_ ] := Lookup[ $nbtNotebooks, nb, Lookup[ $nbtSources, nb, { } ] ];
    nbtFE[ "Cells", nb_ ] := CellObject[ #, "instance" ] & /@ nbtList[ nb ][[ All, 1 ]];
    nbtFE[ "Cells", nb_, style_ ] := CellObject[ First @ #, "instance" ] & /@ Select[ nbtList @ nb, MatchQ[ Last @ #, Cell[ __, style, ___ ] ] & ];
    nbtFE[ "Read", nb_, cells_List ] := Lookup[ Association[ Rule @@@ nbtList @ nb ], First /@ cells ];
    nbtFE[ "Locks", nb_, cells_List ] := { FreeQ[ #, Editable -> False ], FreeQ[ #, Deletable -> False ] } & /@ nbtFE[ "Read", nb, cells ];
    nbtFE[ "NotebookLocks", _ ] := $nbtNotebookLocks;
    nbtFE[ "Write", nb_, writes_List ] := If[ TrueQ @ $nbtWriteFails, $Failed, AppendTo[ $nbtWrites, writes ]; Scan[ nbtWrite[ nb, # ] &, writes ] ];
    nbtFE[ "Close", nb_ ] := (AppendTo[ $nbtClosed, nb ]; KeyDropFrom[ $nbtNotebooks, nb ];);
    (* the comparison of a file against a snapshot gives $nbtDiffResult, and the one against a Notebook expression marks
       1 cell. Showing the edits of an open notebook in place gives the failure $nbtDiffResult, or what was shown so far
       with the source's cells as the order (the source does not get the edits). *)
    nbtFE[ "ShowDiff", source_, snapshot_NotebookObject, edited_ ] := (AppendTo[ $nbtShown, { source, snapshot, edited } ]; $nbtDiffResult);
    nbtFE[ "ShowDiff", source_, notebook_Notebook ] := (AppendTo[ $nbtShown, { source, notebook } ]; 1);
    nbtFE[ "ShowDiff", source_NotebookObject, snapshot_NotebookObject, edited_, start_List, shown_Association ] := (
        AppendTo[ $nbtShown, { source, snapshot, edited } ];
        If[ FailureQ @ $nbtDiffResult,
            $nbtDiffResult,
            <| shown, "Order" -> nbtList[ source ][[ All, 1 ]], "Cells" -> Lookup[ shown, "Cells", <| |> ] |>
        ]
    );
    nbtFE[ "FinishDiff", nb_, options_ ] := AppendTo[ $nbtFinished, { nb, options } ];

    nbtWrite[ nb_, { "Replace", uuid_, cell_ } ] :=
        $nbtNotebooks[ nb ] = Replace[ $nbtNotebooks @ nb, { uuid, _ } :> { uuid, DeleteCases[ cell, ExpressionUUID -> uuid ] }, { 1 } ];
    nbtWrite[ nb_, { "Delete", uuids_ } ] := $nbtNotebooks[ nb ] = DeleteCases[ $nbtNotebooks @ nb, { Alternatives @@ uuids, _ } ];
    nbtWrite[ nb_, { "Insert", anchor_, position_, cells_ } ] := With[
        {
            list = $nbtNotebooks @ nb,
            new  = { FirstCase[ #, (ExpressionUUID -> uuid_) :> uuid ], DeleteCases[ #, ExpressionUUID -> _ ] } & /@ cells
        },
        With[ { at = If[ anchor === None, 0, First @ FirstPosition[ list[[ All, 1 ]], anchor ] - Boole[ position === "Before" ] ] },
            $nbtNotebooks[ nb ] = Join[ Take[ list, at ], new, Drop[ list, at ] ]
        ]
    ];

    (* Evaluates with the tools on the made-up front end, where the user is working in $nbtSource, and with nothing
       left of the tools' state afterwards *)
    nbtWithFE // Attributes = { HoldFirst };
    nbtWithFE[ eval_ ] := UsingFrontEnd @ Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits     = False,
            Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd = nbtFE,
            Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks  = $nbtListed &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`userNotebook     = $nbtUser &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots       = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshotCount   = 0,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables      = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs      = <| |>,
            (* what reading a graphic stores, and the keys that reading made *)
            Wolfram`Chatbook`Common`$attachments                          = <| |>,
            Wolfram`Chatbook`Common`$notebookAttachments                  = <| |>,
            (* no chat: the snapshots and the tables of ids belong to None *)
            Wolfram`Chatbook`$ChatHandlerData                             = <| |>,
            $nbtUser       = $nbtSource,
            $nbtSources    = <| $nbtSource -> $nbtSourceCells, $nbtOther -> { { "o1", Cell[ "Another notebook", "Text" ] } } |>,
            $nbtNotebooks  = <| |>,
            $nbtCount      = 0,
            $nbtWrites     = { },
            $nbtClosed     = { },
            $nbtShown      = { },
            $nbtFinished   = { },
            $nbtDiffResult = 1,
            $nbtType       = Missing[ "NotAvailable" ],
            $nbtExcluded   = False,
            $nbtWriteFails = False,
            (* { Editable, Deletable } of every notebook *)
            $nbtNotebookLocks = { True, True },
            (* a notebook that the user closed. The front end still gives its cells, as it does when a copy of its
               file is open (GH#1968). *)
            $nbtClosedSource = None
        },
        eval
    ];

    (* The cells of the n-th snapshot, and their styles *)
    nbtCells[ n_Integer ] := $nbtNotebooks[ NotebookObject[ "snapshot-" <> ToString @ n ] ][[ All, 2 ]];
    nbtCells[ ] := nbtCells[ 1 ];
    nbtStyles[ n___ ] := Cases[ nbtCells @ n, Cell[ _, arguments___ ] :> Cases[ { arguments }, _String ] ];

    (* Evaluates as a tool call of the chat with this ConversationUUID *)
    nbtChat // Attributes = { HoldRest };
    nbtChat[ id_String, eval_ ] :=
        Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> <| "ConversationUUID" -> id |> |> }, eval ];

    (* Evaluates with a made-up evaluator as the evaluator tool of the chat: evaluateToCells gives what results has for
       the code of a cell (no cells if it has nothing), and the code is kept. *)
    nbtEvaluator // Attributes = { HoldRest };
    nbtEvaluator[ results_Association, eval_ ] := Block[
        {
            $nbtEvaluated = { },
            Wolfram`Chatbook`Common`$selectedTools  = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`evaluateToCells = Function[ { code },
                AppendTo[ $nbtEvaluated, code ];
                Lookup[ results, code, <| "Cells" -> { }, "Left" -> { } |> ]
            ]
        },
        eval
    ];

    (* The cells that a made-up evaluator gives *)
    nbtCellsResult[ cells___Cell ] := <| "Cells" -> { cells }, "Left" -> { } |>;
    nbtOutput[ boxes_ ] := Cell[ BoxData @ boxes, "Output" ];

    (* What Chatbook gives the model for a tool call that is written with the Simple tool method *)
    nbtRespond[ text_String ] := Wolfram`Chatbook`SendChat`Private`toolResponseString @ GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> Values @ $nbtTools |>,
        Last @ Wolfram`Chatbook`Common`simpleToolRequestParser @ text
    ];

    (* The real front end with a hidden copy of the notebook as its snapshot, and with no "AutoApplyNotebookEdits" of the
       session or $FrontEnd. copies is a symbol that gets the copies, which the test closes. *)
    nbtRealFE // Attributes = { HoldAll };
    nbtRealFE[ copies_Symbol, eval_ ] := UsingFrontEnd @ Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits   = False,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots     = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshotCount = 0,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables    = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs    = <| |>,
            Wolfram`Chatbook`$ChatHandlerData                           = <| |>
        },
        Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd },
            PrependTo[
                DownValues @ Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd,
                HoldPattern @ Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd[ "Snapshot", source_ ] :> Last @ AppendTo[
                    copies,
                    NotebookPut[
                        Replace[ source, { None :> Notebook @ { }, file_String :> Get @ file, nb_ :> NotebookGet[ nb, "IncludeUUIDs" -> True ] } ],
                        Visible -> False
                    ]
                ]
            ];
            WithoutGlobalChatSetting[ "AutoApplyNotebookEdits", eval ]
        ]
    ];

    (* Whether a test can show a comparison in a real notebook: its cells have ExpressionUUIDs, and the front end is
       one of 16.0+, the only ones that the tools are enabled for (notebookToolsSupportedQ). A comparison gives the
       notebook a private stylesheet, and the front end of 15.0 on Linux crashes or hangs at a later change of a
       global option once notebooks that were given one have been closed. *)
    nbtShowsDiffQ[ source_NotebookObject ] :=
        Wolfram`Chatbook`Common`sufficientVersionQ[ 16.0 ] && MatchQ[ Cells @ source, { CellObject[ _String, ___ ].. } ];

    (* The contents of the cells of a notebook, each with the cell's own option Deletable if it has one *)
    nbtContents[ nb_NotebookObject ] := Replace[
        NotebookRead @ Cells @ nb,
        { Cell[ content_, ___, Deletable -> deletable_, ___ ] :> { content, deletable }, Cell[ content_, ___ ] :> content },
        { 1 }
    ];

    (* Evaluates what the button Accept All or Reject All of CellDiff's toolbar does. Gives the number of cells that still
       show a change, and the contents of all cells. *)
    nbtResolveAll[ nb_NotebookObject, name: "AcceptAll"|"RejectAll" ] := (
        ReleaseHold @ ReplaceAll[
            FirstCase[
                NotebookRead @ Cells[ nb, AttachedCell -> True, CellTags -> "NotebookDiffToolbar" ],
                button: ButtonBox[ ___, BoxID -> "NotebookDiff" <> name, ___ ] :>
                    FirstCase[ button, HoldPattern[ ButtonFunction :> f_ ] :> HoldComplete @ f ],
                $Failed,
                Infinity
            ],
            HoldPattern @ EvaluationNotebook[ ] :> nb
        ];
        { Length @ Cells[ nb, CellTags -> "NotebookDiff" ], nbtContents @ nb }
    );

    (* Results of the tools for a real notebook, with its id written as ID: the id is the handle of its snapshots *)
    nbtWithoutID[ id_String, results_ ] := results /. s_String :> StringReplace[ s, id -> "ID" ];

    (* What WriteCells gives if it changes nothing *)
    $nbtNothing  = "Nothing was changed: the cells read as before. Attributes that a tag leaves out keep their values: to remove one, give it empty, e.g. <cell id='c3' CellTags=''/>.";

    (* What a tool gives for the unknown cell c9: label names the notebook, and name is what the model gives as notebook *)
    nbtNoCell[ label_String, name_String ] :=
        label <> " has no cell \"c9\". Cell ids can change between turns, for example when the user accepts or rejects edits: GetOutline with notebook " <> name <> " gives the current ids.";

    $nbtNew   = "<cell style='Text'>\nNew text\n</cell>";
    $nbtText2 = "<cell id='c2' style='Text' CellTags='intro'>\nThe **simple** pendulum, see [the docs](https://www.wolfram.com).\n</cell>";
    $nbtBody3 = "H = <RawBoxes>FractionBox[SuperscriptBox[\"p\", \"2\"], RowBox[{\"2\", \" \", \"m\"}]]</RawBoxes> - g";
    $nbtText3 = "<cell id='c3' style='Input' CellLabel='In[1]:='>\n" <> $nbtBody3 <> "\n</cell>";
    Null,
    Null,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Registration*)

(* The eight tools are default tools, in order, hidden from the tool manager. Each is found by the machine name a model
   calls it by (EditInCell's canonical name from "edit_incell" would be "EditIncell", so its "Name" is "edit_in_cell"). *)
VerificationTest[
    {
        Keys @ Wolfram`Chatbook`Tools`NotebookTools`$notebookToolSpecs,
        Select[ Keys @ Wolfram`Chatbook`$DefaultTools, MemberQ[ $nbtNames, # ] & ],
        Union[ #[ "Data" ][ "Hidden" ] & /@ Values @ $nbtTools ],
        #[ "Name" ] & /@ Values @ $nbtTools,
        Wolfram`Chatbook`Common`toolShortName /@ Values @ $nbtTools,
        AllTrue[ Values @ $nbtTools, Wolfram`Chatbook`Common`getToolByName[ #[ "Name" ] ] === # & ]
    },
    {
        $nbtNames,
        $nbtNames,
        { True },
        {
            "list_notebooks", "open_notebook", "get_outline", "read_cells", "search_notebook", "edit_in_cell",
            "write_cells", "close_notebook"
        },
        { "nb_list", "nb_open", "nb_outline", "nb_cells", "nb_find", "nb_edit", "nb_write", "nb_close" },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Registration"
]

(* The Simple tool method matches a command after "/" without a word boundary, so no default tool's command may start
   with another one's (or be the same) *)
VerificationTest[
    Select[
        Permutations[ Wolfram`Chatbook`Common`toolShortName /@ Values @ Wolfram`Chatbook`$DefaultTools, { 2 } ],
        StringStartsQ[ #[[ 1 ]], #[[ 2 ]] ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShortNames"
]

(* The parameters in order, and the required ones, which come first: the Simple tool method reads values without
   names in this order. No tool needs the notebook parameter. ReadCells has cells first, so that "/nb_cells" and then
   "selection" or "c3-c5" is a value of cells (NotebookTools-SimpleToolCalls-ReadCells). *)
VerificationTest[
    Map[ { Keys @ #[ "properties" ], #[ "required" ] } &, #[ "JSONSchema" ] & /@ $nbtTools ],
    <|
        "ListNotebooks"  -> { { }, { } },
        "OpenNotebook"   -> { { "notebook" }, { } },
        "GetOutline"     -> { { "notebook", "offset", "limit" }, { } },
        "ReadCells"      -> { { "cells", "notebook", "full" }, { } },
        "SearchNotebook" -> { { "query", "notebook", "regex", "cells", "styles", "limit" }, { "query" } },
        "EditInCell"     -> { { "cell", "edits", "notebook", "evaluate" }, { "cell", "edits" } },
        "WriteCells"     -> { { "cells", "notebook", "evaluate" }, { "cells" } },
        "CloseNotebook"  -> { { "notebook" }, { } }
    |>,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Parameters"
]

(* Every request of a sidebar or Notebook Assistant chat carries the tools' descriptions and parameter help (see the
   performance rules in AGENTS.md): their size stays bounded. It is 4782 characters. *)
VerificationTest[
    Total @ StringLength @ Flatten @ {
        #[ "Description" ] & /@ Values @ $nbtTools,
        Cases[ #[ "Data" ][ "Parameters" ] & /@ Values @ $nbtTools, KeyValuePattern[ "Help" -> help_String ] :> help, Infinity ]
    },
    _Integer? (LessEqualThan[ 4800 ]),
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-PromptSize"
]

(* The tools' file has its own context, but a name that Common declares is the shared symbol there too: a helper
   that was defined under the name cellStyles cleared the function that the rest of Chatbook calls with a CellObject
   (sending a chat in a chat notebook). No symbol of another context has a definition from the tools' file, but for
   the ones it is there to define. *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb },
        WithCleanup[
            nb = NotebookPut[ Notebook @ { Cell[ "A title", "Title" ], Cell[ "x", "Input", "Extra" ] }, Visible -> False ];
            {
                Wolfram`Chatbook`Common`cellStyles /@ Cells @ nb,
                Complement[
                    Select[
                        StringCases[
                            ReadString @ FileNameJoin @ { DirectoryName[ $TestFileName, 2 ], "Source", "Chatbook", "Tools", "NotebookTools.wl" },
                            StartOfLine ~~ name: (WordCharacter | "$").. ~~ " // beginDefinition" :> name
                        ],
                        Names[ "Wolfram`Chatbook`Tools`NotebookTools`Private`" <> # ] === { } &
                    ],
                    {
                        "notebookEditingPreviewQ", "notebookEditingQ", "notebookToolCallLabels", "notebookToolsSupportedQ",
                        "sectionCells", "selectionReadQ", "setEditApproval", "showChatEdits", "showToolCallEdits", "withNotebookCellSyntax"
                    }
                ]
            },
            NotebookClose @ nb
        ]
    ],
    { { { "Title" }, { "Input", "Extra" } }, { } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SharedNames"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Gating*)

(* Supported in a kernel of 16.0+ outside the cloud whose front end makes snapshots (all made up here). The front end
   is not probed when an earlier condition fails. *)
VerificationTest[
    UsingFrontEnd @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`snapshotPacketQ, $nbtProbes = 0 },
        Wolfram`Chatbook`Tools`NotebookTools`Private`snapshotPacketQ[ ] := ($nbtProbes++; $nbtPacket);
        Module[ { supported },
            supported[ cloud_, version_, packet_ ] := Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits = False,
                    $CloudEvaluation = cloud, Wolfram`Chatbook`Common`sufficientVersionQ = (version >= # &), $nbtPacket = packet
                },
                Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ[ ]
            ];
            {
                supported[ False, 16.0, True ],
                supported[ False, 16.0, False ],
                $nbtProbes,
                supported[ True, 16.0, True ],
                supported[ False, 15.0, True ],
                $nbtProbes
            }
        ]
    ],
    { True, False, 2, False, False, 2 },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Gating-SupportedQ"
]

(* A front end that makes no snapshots (the stock front ends of 15.0 and 16.0) answers the probe with Null: False; one
   that does gives True. Either way, without a message in the Messages window and with the session's console message
   setting as it was *)
VerificationTest[
    UsingFrontEnd @ Module[ { cells, action, result },
        cells  = Length @ Cells @ MessagesNotebook[ ];
        action = CurrentValue[ $FrontEndSession, { MessageOptions, "ConsoleMessageAction" } ];
        result = Wolfram`Chatbook`Tools`NotebookTools`Private`snapshotPacketProbe[ ];
        {
            result,
            Length @ Cells @ MessagesNotebook[ ] - cells,
            CurrentValue[ $FrontEndSession, { MessageOptions, "ConsoleMessageAction" } ] === action
        }
    ],
    { True | False, 0, True },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Gating-Probe"
]

(* The tools are enabled only in the sidebar and the Notebook Assistant window, and only where they are supported; in
   other chats the support isn't checked at all (that would call the front end) *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ, $nbtChecks = 0 },
        Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ[ ] := ($nbtChecks++; $nbtSupported);
        {
            Table[
                Block[ { Wolfram`Chatbook`$WorkspaceChat = workspace, Wolfram`Chatbook`$SidebarChat = sidebar, $nbtSupported = supported },
                    Union[ #[ "Data" ][ "Enabled" ] & /@ Values @ $nbtTools ]
                ],
                { supported, { True, False } },
                { workspace, { True, False } },
                { sidebar, { True, False } }
            ],
            $nbtChecks = 0;
            Block[ { Wolfram`Chatbook`$WorkspaceChat = False, Wolfram`Chatbook`$SidebarChat = False },
                #[ "Data" ][ "Enabled" ] & /@ Values @ $nbtTools
            ],
            $nbtChecks
        }
    ],
    {
        { { { { True }, { True } }, { { True }, { False } } }, { { { False }, { False } }, { { False }, { False } } } },
        { False.. },
        0
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Enabled"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Snapshots*)

(* The reading tools read the notebook the user is working in as it is, under its id, and make no snapshot. What the
   user changes in the notebook is in the next result. *)
VerificationTest[
    nbtWithFE @ {
        StringStartsQ[ nbt[ "GetOutline" ], "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ],
        StringStartsQ[ nbt[ "ReadCells" ], "<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>" ],
        StringStartsQ[ nbt[ "SearchNotebook", <| "query" -> "Mechanics" |> ], "1 match for \"Mechanics\" in abcdef11 (\"Hamiltonian Mechanics\")" ],
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, { 1, 2 } -> Cell[ "Lagrangian Mechanics", "Title" ] ];
        StringStartsQ[ nbt[ "ReadCells" ], "<cell id='c1' style='Title'>\nLagrangian Mechanics\n</cell>" ],
        { $nbtCount, Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots },
        Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ]
    },
    {
        True,
        True,
        True,
        True,
        { 0, <| |> },
        <|
            "notebooks" -> {
                <| "id" -> "abcdef11", "title" -> "Hamiltonian Mechanics", "file" -> "/tmp/Hamiltonian.nb", "modified" -> True, "cells" -> 6, "current" -> True, "snapshot" -> Null |>,
                <| "id" -> "12345678", "title" -> "Other", "file" -> Null, "modified" -> False, "cells" -> 1, "current" -> False, "snapshot" -> Null |>
            },
            "snapshots" -> { }
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-DefaultNotebook"
]

(* The first edit makes the snapshot, of the notebook as the user has it then, and says so. After it the reading tools
   read the snapshot, which has the edit, also when they name the notebook. *)
VerificationTest[
    nbtWithFE @ {
        nbt[ "ReadCells", <| "cells" -> "c5" |> ],
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, { 1, 2 } -> Cell[ "Lagrangian Mechanics", "Title" ] ];
        nbt[ "EditInCell", <| "cell" -> "c5", "edits" -> { <| "oldText" -> "motion", "newText" -> "rest" |> } |> ],
        $nbtCount,
        nbtCells[ ][[ 1 ]],
        nbt[ "ReadCells", <| "cells" -> "c5" |> ],
        nbt[ "ReadCells", <| "notebook" -> "abcdef11", "cells" -> "c5" |> ],
        Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "snapshots" ],
        $nbtSources[ $nbtSource ][[ 5, 2 ]]
    },
    {
        "<cell id='c5' style='Section'>\nEquations of motion\n</cell>",
        "Edited c5 of abcdef11. It now reads:\n<cell id='c5' style='Section'>\nEquations of rest\n</cell>",
        1,
        Cell[ "Lagrangian Mechanics", "Title" ],
        "<cell id='c5' style='Section'>\nEquations of rest\n</cell>",
        "<cell id='c5' style='Section'>\nEquations of rest\n</cell>",
        { <| "notebook" -> "abcdef11", "title" -> "Hamiltonian Mechanics", "source" -> "abcdef11", "edited" -> True |> },
        Cell[ "Equations of motion", "Section" ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SnapshotAtFirstEdit"
]

(* An edit that fails, and one that changes nothing, leave no snapshot *)
VerificationTest[
    nbtWithFE @ {
        nbtEditCell[ "c2", "Pendulum" -> "x" ],
        nbt[ "ReadCells", <| "cells" -> "c2" |> ]; nbt[ "WriteCells", <| "cells" -> $nbtText2 |> ],
        { $nbtCount, $nbtClosed, Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots },
        { nbtShow[ ], $nbtShown },
        nbtWriteCells @ $nbtNew
    },
    {
        "The oldText \"Pendulum\" does not occur in the content of c2 of abcdef11 (\"Hamiltonian Mechanics\"). Copy it exactly from ReadCells. Nothing was written.",
        $nbtNothing,
        { 2, { NotebookObject[ "snapshot-1" ], NotebookObject[ "snapshot-2" ] }, <| |> },
        { { }, { } },
        "Wrote to abcdef11: new c7 (Text) at the end."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-NoSnapshotWithoutEdits"
]

(* Models guess a handle: one that is not open in a chat without snapshots is the user's notebook too. Another open
   notebook is named by its id, its title or its file, and is read as it is. Once the chat has a snapshot of a notebook,
   that is what is read. With several snapshots the tool says which there are, and a name that is nothing, or more
   than one notebook, is an error. *)
VerificationTest[
    nbtWithFE @ {
        StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> "s1" |> ], "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ],
        StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> "12345678" |> ], "12345678 (\"Other\"), 1 cells" ],
        StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> " Other " |> ], "12345678 (\"Other\"), 1 cells" ],
        nbt[ "GetOutline", <| "notebook" -> "nothing" |> ],
        Block[ { $nbtListed = Append[ $nbtListed, <| First @ $nbtListed, "ID" -> "abcdef22" |> ] }, nbt[ "GetOutline", <| "notebook" -> "Hamiltonian Mechanics" |> ] ],
        $nbtCount,
        nbtWriteCells @ $nbtNew; nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ]; nbt[ "GetOutline" ],
        StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> "12345678" |> ], "12345678 (\"Other\"), 2 cells" ],
        nbt[ "GetOutline", <| "notebook" -> "s7" |> ],
        nbt[ "CloseNotebook", <| "notebook" -> "s7" |> ],
        $nbtCount
    },
    {
        True,
        True,
        True,
        "\"nothing\" is not an open snapshot, and no open notebook or .nb file matches it.",
        "\"Hamiltonian Mechanics\" matches more than one notebook: abcdef11 (\"Hamiltonian Mechanics\"), abcdef22 (\"Hamiltonian Mechanics\"). Give its id, its title or its file.",
        0,
        "Several snapshots are open: abcdef11 (\"Hamiltonian Mechanics\"), 12345678 (\"Other\"). Give one of them as notebook.",
        True,
        "\"s7\" is not an open snapshot (open: abcdef11 (\"Hamiltonian Mechanics\"), 12345678 (\"Other\")), and no open notebook or .nb file matches it.",
        "\"s7\" is not an open snapshot (open: abcdef11 (\"Hamiltonian Mechanics\"), 12345678 (\"Other\")).",
        2
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-NotebookArgument"
]

(* The snapshot of an open notebook only lasts for its call, so without notebook (or with a guessed handle, s1) a later
   call of the turn goes to the open notebook that the turn edited, not to the user's notebook with the other one's
   cell ids. After edits of two notebooks it says which they are, as for two snapshots. *)
VerificationTest[
    nbtWithFE @ {
        nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ],
        Wolfram`Chatbook`Common`showToolCallEdits[ ]; Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots,
        nbtWriteCells @ $nbtNew,
        Wolfram`Chatbook`Common`showToolCallEdits[ ]; nbtWriteCells[ $nbtNew, "notebook" -> "s1" ],
        Wolfram`Chatbook`Common`showToolCallEdits[ ]; nbtWriteCells[ $nbtNew, "notebook" -> "abcdef11" ],
        Wolfram`Chatbook`Common`showToolCallEdits[ ]; nbtWriteCells @ $nbtNew,
        nbtShow[ ]; nbtWriteCells @ $nbtNew
    },
    {
        "Wrote to 12345678: new c2 (Text) at the end.",
        { },
        "Wrote to 12345678: new c3 (Text) at the end.",
        "Wrote to 12345678: new c4 (Text) at the end.",
        "Wrote to abcdef11: new c7 (Text) at the end.",
        "Several notebooks could be meant: abcdef11 (\"Hamiltonian Mechanics\"), 12345678 (\"Other\"). Give one of them as notebook.",
        "Wrote to abcdef11: new c8 (Text) at the end."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-NotebookArgument-Edited"
]

(* The labels of the tools' calls name the notebook that they work on (see Tools/ToolCallLabels.wl): the notebook the
   user is working in, a notebook named by its id or its title, or the source of a snapshot. OpenNotebook without a
   notebook (a new one) and a name that is nothing have the default labels. The notebook is only looked for while the
   call is in progress: a finished call (with a result) has the default labels, unless it has the labels from when its
   tool was evaluated (NotebookTools-ToolCallLabels-Run). Without the installed Chatbook's text resources, the labels
   are in English: *)
VerificationTest[
    nbtWithFE @ nbtChat[ "chat-labels",
        Module[ { label },
            label[ name_String, params_Association, more___ ] := Wolfram`Chatbook`Common`toolCallLabels[
                $nbtTools[ name ],
                Missing[ ],
                "Complete",
                <| "Parameters" -> params, more |>
            ];
            {
                label[ "GetOutline", <| |> ],
                label[ "ReadCells", <| "notebook" -> "12345678" |> ],
                label[ "OpenNotebook", <| "notebook" -> " Other " |> ],
                label[ "OpenNotebook", <| "notebook" -> "" |> ],
                label[ "GetOutline", <| "notebook" -> "nothing" |> ],
                label[ "GetOutline", <| |>, "Result" -> "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ],
                nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ]; label[ "CloseNotebook", <| "notebook" -> "12345678" |> ],
                nbt[ "CloseNotebook", <| "notebook" -> "12345678" |> ]; label[ "CloseNotebook", <| "notebook" -> "12345678" |> ]
            }
        ]
    ],
    {
        { "Reading Hamiltonian Mechanics", "Read Hamiltonian Mechanics" },
        { "Reading cells in Other", "Read cells in Other" },
        { "Opening Other", "Opened Other" },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneOpenNotebook" ] },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneGetOutline" ] },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneGetOutline" ] },
        { "Closing Other", "Closed Other" },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneCloseNotebook" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ToolCallLabels"
]

(* The labels of a call are made right before its tool is evaluated, and kept for its tool ID, so that the finished
   call names the notebook that it worked on, also when that has changed since (here CloseNotebook closed it): *)
VerificationTest[
    nbtWithFE @ nbtChat[ "chat-run-labels",
        Block[ { Wolfram`Chatbook`Tools`Private`$runToolCallLabels = <| |> },
            Module[ { request, labels, response },
                nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ];
                request  = LLMToolRequest[ "close_notebook", <| "notebook" -> "12345678" |>, "call" ];
                labels   = Wolfram`Chatbook`Common`runToolCallLabels @ request;
                response = GenerateLLMToolResponse[ LLMConfiguration @ <| "Tools" -> { $nbtTools[ "CloseNotebook" ] } |>, request ];
                Wolfram`Chatbook`Common`keepToolCallLabels[ "run0001", labels ];
                {
                    labels,
                    response[ "Output" ],
                    Wolfram`Chatbook`Common`finishedToolCallLabels[ "run0001", response ],
                    Wolfram`Chatbook`Common`finishedToolCallLabels[ "run0002", response ]
                }
            ]
        ]
    ],
    {
        { "Closing Other", "Closed Other" },
        "Closed 12345678; its edits were discarded.",
        { "Closing Other", "Closed Other" },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneCloseNotebook" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ToolCallLabels-Run"
]

(* NotebookReader's labels name the notebook that the user is working in by its window title: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb = CreateDocument[ { }, WindowTitle -> "Reader Notes", Visible -> False ] },
        WithCleanup[
            Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`Private`userNotebook = nb &
                },
                Wolfram`Chatbook`Common`toolCallLabels[
                    Wolfram`Chatbook`$DefaultTools[ "NotebookReader" ],
                    Missing[ ],
                    "Complete",
                    <| "Parameters" -> <| "scope" -> "all" |> |>
                ]
            ],
            NotebookClose @ nb
        ]
    ],
    { "Reading Reader Notes", "Read Reader Notes" },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ToolCallLabels-NotebookReader"
]

(* A ReadCells call for the user's selection (cells "selection") reads that notebook as well, whatever its notebook
   parameter says, and has the same labels. A finished call has the default ones: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb = CreateDocument[ { }, WindowTitle -> "Reader Notes", Visible -> False ], label },
        label[ info_Association ] := Wolfram`Chatbook`Common`toolCallLabels[
            Wolfram`Chatbook`$DefaultTools[ "ReadCells" ],
            Missing[ ],
            "Complete",
            info
        ];
        WithCleanup[
            Block[
                {
                    Wolfram`Chatbook`Tools`NotebookTools`Private`userNotebook = nb &
                },
                {
                    label @ <| "Parameters" -> <| "cells" -> " Selection ", "notebook" -> "", "full" -> "" |> |>,
                    label @ <| "Parameters" -> <| "cells" -> "selection", "notebook" -> "no such notebook" |> |>,
                    label @ <| "Parameters" -> <| "cells" -> "selection" |>, "Result" -> "<cell id='c1' style='Text'>\nx\n</cell>" |>
                }
            ],
            NotebookClose @ nb
        ]
    ],
    {
        { "Reading Reader Notes", "Read Reader Notes" },
        { "Reading Reader Notes", "Read Reader Notes" },
        { _, _[ "ChatbookStrings", "FormattingToolLabelDoneReadCells" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ToolCallLabels-SelectionRead"
]

(* Save As gives the notebook a new NotebookObject: the first element changes, and the second, its window, stays, as
   does its id. The chat's snapshot of it is still its snapshot: ListNotebooks says so, a call that names it by its id
   edits that snapshot, and the end of the turn shows one comparison (GH#2021). *)
VerificationTest[
    nbtWithFE @ Module[ { window, before, after },
        window = "abcdef11-0000-4000-8000-0000000000aa";
        before = NotebookObject[ "abcdef11-0000-4000-8000-000000000001", window ];
        after  = NotebookObject[ "cf1395d1-0000-4000-8000-000000000003", window ];
        Block[
            {
                $nbtUser    = before,
                $nbtSources = <| before -> $nbtSourceCells |>,
                $nbtListed  = { <| First @ $nbtListed, "NotebookObject" -> before |> }
            },
            nbtWriteCells @ $nbtNew;
            $nbtUser = after;
            $nbtSources[ after ] = $nbtSources[ before ];
            $nbtListed = { <| First @ $nbtListed, "NotebookObject" -> after, "File" -> "/tmp/Hamiltonian 2.nb" |> };
            {
                Lookup[ Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "notebooks" ], "snapshot" ],
                nbtWriteCells[ $nbtNew, "notebook" -> "abcdef11" ],
                nbtShow[ ],
                Length @ $nbtShown
            }
        ]
    ],
    { { "abcdef11" }, "Wrote to abcdef11: new c8 (Text) at the end.", { }, 1 },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SaveAs-GH#2021"
]

(* The notebook context shows the NotebookObject, and models give its first UUID as notebook: the whole UUID, in any
   letter case, names the notebook too, and a start of it does not. Copies of a file share that UUID, so with a copy
   open it matches more than one notebook. The NotebookObject as text names the notebook by its window, also when a
   copy is open (GH#2070). *)
VerificationTest[
    nbtWithFE @ Module[ { uuid, source, copy },
        uuid   = "6bbe5b1e-a801-9b45-b053-3e169e614b6a";
        source = NotebookObject[ uuid, "abcdef11-0000-4000-8000-0000000000aa" ];
        copy   = NotebookObject[ uuid, "abcdef22-0000-4000-8000-0000000000bb" ];
        Block[
            {
                $nbtUser    = source,
                $nbtSources = <| source -> $nbtSourceCells |>,
                $nbtListed  = { <| First @ $nbtListed, "NotebookObject" -> source |>, Last @ $nbtListed }
            },
            {
                StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> uuid |> ], "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ],
                nbt[ "ReadCells", <| "notebook" -> ToUpperCase @ uuid, "cells" -> "c1" |> ],
                nbt[ "GetOutline", <| "notebook" -> StringTake[ uuid, 8 ] |> ],
                StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> ToString[ source, InputForm ] |> ], "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ],
                Block[ { $nbtListed = Append[ $nbtListed, <| First @ $nbtListed, "NotebookObject" -> copy, "ID" -> "abcdef22", "Title" -> "Copy" |> ] },
                    {
                        nbt[ "GetOutline", <| "notebook" -> uuid |> ],
                        StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> ToString[ copy, InputForm ] |> ], "abcdef22 (\"Copy\")" ]
                    }
                ]
            }
        ]
    ],
    {
        True,
        "<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>",
        "\"6bbe5b1e\" is not an open snapshot, and no open notebook or .nb file matches it.",
        True,
        {
            "\"6bbe5b1e-a801-9b45-b053-3e169e614b6a\" matches more than one notebook: abcdef11 (\"Hamiltonian Mechanics\"), abcdef22 (\"Copy\"). Give its id, its title or its file.",
            True
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-NotebookUUID-GH#2070"
]

(* Without a notebook that the user is working in, the tools say what to do, and CloseNotebook and the end of the
   turn open nothing *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtUser = None },
        { nbt[ "ReadCells" ], nbt[ "CloseNotebook" ], nbtShow[ ], $nbtCount }
    ],
    {
        "The notebook the user is working in was not found. OpenNotebook opens a notebook that ListNotebooks lists.",
        "No snapshot is open.",
        { },
        0
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-NoUserNotebook"
]

(* OpenNotebook reads a listed notebook, named by its id (or a start of it, or its whole UUID), its title or its file,
   as it is: it gives a line about the notebook and its cells, and makes no snapshot. Once the chat has edited the
   notebook, it gives the snapshot. The name is taken without the quotes and the white space that a model puts around
   it: a file, a title and a handle in quotes are the same notebooks (the file is not read from the disk). *)
VerificationTest[
    nbtWithFE @ {
        nbt[ "OpenNotebook", <| "notebook" -> "12345678" |> ],
        nbt[ "OpenNotebook", <| "notebook" -> " Other " |> ],
        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> "ABCDEF" |> ], "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 6 cells.\n\n<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>\n\n" ],
        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> "abcdef11-0000-4000-8000-000000000001" |> ], "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 6 cells." ],
        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> "/tmp/Hamiltonian.nb" |> ], "abcdef11 " ],
        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> " \"/tmp/Hamiltonian.nb\"" |> ], "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 6 cells." ],
        StringStartsQ[ nbt[ "ReadCells", <| "notebook" -> "'Other'" |> ], "<cell id='c1' style='Text'>\nAnother notebook\n</cell>" ],
        nbt[ "OpenNotebook", <| "notebook" -> "abc" |> ],
        $nbtCount,
        nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ]; nbt[ "OpenNotebook", <| "notebook" -> "12345678" |> ],
        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> "\"12345678\"" |> ], "12345678 (\"Other\"): a snapshot of the notebook 12345678 with your edits, 2 cells." ]
    },
    {
        "12345678 (\"Other\"): an open notebook, 1 cells.\n\n<cell id='c1' style='Text'>\nAnother notebook\n</cell>",
        "12345678 (\"Other\"): an open notebook, 1 cells.\n\n<cell id='c1' style='Text'>\nAnother notebook\n</cell>",
        True,
        True,
        True,
        True,
        True,
        "\"abc\" is not an open snapshot, and no open notebook or .nb file matches it.",
        0,
        "12345678 (\"Other\"): a snapshot of the notebook 12345678 with your edits, 2 cells.\n\n<cell id='c1' style='Text'>\nAnother notebook\n</cell>\n\n<cell id='c2' style='Text'>\nNew text\n</cell>",
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-OpenNotebook"
]

(* The names of files are compared as text: expanded, with one kind of separator, and without regard to letter case
   where the file system has none. A listed notebook is found by its file in any such spelling and read as it is.
   Nothing is asked of the disk or the network: where letter case counts, the name of a file that exists in another
   case is another file, whatever the file system takes it for, and a name on an address that does not answer takes
   no time. *)
VerificationTest[
    nbtWithFE @ Module[ { same = Wolfram`Chatbook`Tools`NotebookTools`Private`sameFileQ, file },
        file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            {
                Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$ignoreFileCase = True },
                    {
                        StringStartsQ[ nbt[ "OpenNotebook", <| "notebook" -> "/TMP/sub/../HAMILTONIAN.NB" |> ], "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 6 cells." ],
                        same[ file, ToUpperCase @ file ]
                    }
                ],
                Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$ignoreFileCase = False },
                    {
                        nbt[ "OpenNotebook", <| "notebook" -> "/TMP/HAMILTONIAN.NB" |> ],
                        same[ file, ToUpperCase @ file ],
                        same[ "/tmp/sub/../Hamiltonian.nb", "/tmp/./Hamiltonian.nb" ]
                    }
                ],
                First @ AbsoluteTiming[ same[ "\\\\192.0.2.1\\share\\x.nb", file ] ] < 1,
                $nbtCount
            },
            DeleteFile @ file
        ]
    ],
    {
        { True, True },
        { "\"/TMP/HAMILTONIAN.NB\" is not an open snapshot, and no open notebook or .nb file matches it.", False, True },
        True,
        0
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FileNames"
]

(* A .nb file that is not open is opened as a snapshot, which the result says, and is then read from it. Without its
   argument OpenNotebook makes a new notebook. Cells that do not fit into one result are an outline. A file whose
   notebook says that it is excluded from chats is not opened: its snapshot is closed again. *)
VerificationTest[
    nbtWithFE @ Module[ { file, name },
        file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            (* what the tools open is the name that they were given, expanded: here in another spelling *)
            name = ExpandFileName @ file;
            file = StringReplace[ name, $PathnameSeparator -> "/" ];
            $nbtSources[ name ] = $nbtSourceCells;
            {
                StringStartsQ[
                    nbt[ "OpenNotebook", <| "notebook" -> file |> ],
                    "Opened s1 (\"" <> FileNameTake @ file <> "\"), a snapshot of the notebook.\n\ns1 (\"" <> FileNameTake @ file <> "\"): a snapshot of " <> name <> ", 6 cells.\n\n<cell id='c1'"
                ],
                nbt[ "ReadCells", <| "notebook" -> file, "cells" -> "c5" |> ],
                nbt[ "OpenNotebook" ],
                Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$readBudget = 100, Wolfram`Chatbook`Tools`NotebookTools`Private`$outlineLimit = 2 },
                    nbt[ "OpenNotebook", <| "notebook" -> "abcdef11" |> ]
                ],
                Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "snapshots" ][[ All, "source" ]] === { name, Null },
                $nbtCount,
                nbt[ "CloseNotebook", <| "notebook" -> "s1" |> ];
                Block[ { $nbtExcluded = True }, nbt[ "ReadCells", <| "notebook" -> file |> ] ] === "\"" <> FileNameTake @ file <> "\" is a notebook that the user excluded from AI chats, so it is not read or edited.",
                { $nbtCount, Last @ $nbtClosed, Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots }
            },
            DeleteFile @ file
        ]
    ],
    {
        True,
        "<cell id='c5' style='Section'>\nEquations of motion\n</cell>",
        "s2 (\"Untitled\"): a snapshot of a new notebook, 0 cells.",
        "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 6 cells. They do not fit into one result, so this is an outline (id, style, start of content):\nc1 (Title) Hamiltonian Mechanics\nc2 (Text) The **simple** pendulum, see [the docs](https://www.wolfram.com).\n[Cells 1-2 of 6. GetOutline with offset 3 gives the next ones.]",
        True,
        2,
        True,
        { 3, NotebookObject[ "snapshot-3" ], { "s2" } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-OpenNotebook-FileAndNew"
]

(* A snapshot belongs to the chat that opened it: another chat does not see it and reads the notebook, and when that
   chat edits the same notebook the stale snapshot is closed. At most $maxSnapshots are open, and a snapshot of an
   earlier chat makes room. *)
VerificationTest[
    nbtWithFE @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$maxSnapshots = 3 },
        {
            nbtChat[ "chat-1", nbtWriteCells @ $nbtNew; nbt[ "OpenNotebook" ]; nbt[ "OpenNotebook" ]; nbt[ "OpenNotebook" ] ],
            nbtChat[ "chat-1", nbt[ "CloseNotebook", <| "notebook" -> "s2" |> ] ],
            nbtChat[ "chat-2", nbt[ "CloseNotebook" ] ],
            nbtChat[ "chat-2", StringStartsQ[ nbt[ "GetOutline" ], "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells" ] ],
            (* two snapshots are open, so there is room: chat-1's is closed because it is of the same notebook *)
            nbtChat[ "chat-2", StringStartsQ[ nbt[ "WriteCells", <| "cells" -> $nbtNew |> ], "Wrote to abcdef11: " ] ],
            $nbtClosed,
            (* the second one is the fourth snapshot: s1 of chat-1 makes room *)
            nbtChat[ "chat-2", nbt[ "OpenNotebook" ]; StringStartsQ[ nbt[ "OpenNotebook" ], "s4 " ] ],
            $nbtClosed,
            nbtChat[ "chat-1", nbt[ "CloseNotebook" ] ]
        }
    ],
    {
        "3 snapshots are open already, the most there can be: abcdef11 (\"Hamiltonian Mechanics\"), s1 (\"Untitled\"), s2 (\"Untitled\"). Close one with CloseNotebook before opening another.",
        "Closed s2; its edits were discarded.",
        "No snapshot is open.",
        True,
        True,
        { NotebookObject[ "snapshot-3" ], NotebookObject[ "snapshot-1" ] },
        True,
        { NotebookObject[ "snapshot-3" ], NotebookObject[ "snapshot-1" ], NotebookObject[ "snapshot-2" ] },
        "No snapshot is open."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ChatSnapshots"
]

(* CloseNotebook closes the snapshot and discards its edits: the user's notebook is as it was. A snapshot that the
   front end can't make is an error. *)
VerificationTest[
    nbtWithFE @ {
        nbtWriteCells @ $nbtNew; nbt[ "CloseNotebook" ],
        $nbtClosed,
        Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "snapshots" ],
        $nbtSources[ $nbtSource ] === $nbtSourceCells,
        Block[ { $nbtListed = { <| "NotebookObject" -> "fail", "ID" -> "ffffffff", "Title" -> "Broken", "File" -> None, "Modified" -> False |> } },
            nbtWriteCells[ $nbtNew, "notebook" -> "ffffffff" ]
        ]
    },
    {
        "Closed abcdef11; its edits were discarded.",
        { NotebookObject[ "snapshot-1" ] },
        { },
        True,
        "The front end could not make a snapshot of \"Broken\"."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-CloseNotebook"
]

(* An error is a failure whose text Chatbook gives the model *)
VerificationTest[
    nbtWithFE @ $nbtTools[ "CloseNotebook" ][ <| |> ],
    KeyValuePattern @ { "Result" -> Failure[ "NotebookToolError", _ ], "String" -> "No snapshot is open." },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ErrorResult"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Reading*)

(* ReadCells gives the cells in the cell syntax: ids, styles, labels and tags in the tag, text as Markdown, code as
   typed with its boxes in <RawBoxes>, and a generated cell as the Markdown that it always was *)
VerificationTest[
    nbtWithFE @ nbt[ "ReadCells", <| "notebook" -> "abcdef11" |> ],
    StringRiffle[
        {
            "<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>",
            $nbtText2,
            $nbtText3,
            "<cell id='c4' style='Output' CellLabel='Out[1]='>\n42\n</cell>",
            "<cell id='c5' style='Section'>\nEquations of motion\n</cell>",
            "<cell id='c6' style='Input'>\nf[x]\n</cell>"
        },
        "\n\n"
    ],
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ReadCells"
]

(* cells takes ids as models write them and ranges, which are the cells from one to the other in the notebook, and
   "all", as text or as a list (a JSON array of a native call). The cells come in the order of the notebook. What
   names no cell or is no range is an error that says what cells takes. *)
VerificationTest[
    nbtWithFE @ Module[ { ids },
        ids[ cells_ ] := StringCases[ nbt[ "ReadCells", <| "cells" -> cells |> ], "<cell id='" ~~ id: WordCharacter.. :> id ];
        {
            ids[ "c5, #C2 - c3; 1" ],
            ids[ "[\"c6\", \"c4\"]" ],
            ids[ { "c6", "c2-c1" } ],
            nbt[ "ReadCells", <| "cells" -> "c2, c9" |> ],
            nbt[ "ReadCells", <| "cells" -> " All " |> ] === nbt[ "ReadCells" ],
            StringStartsQ[ nbt[ "SearchNotebook", <| "query" -> "i", "cells" -> "all" |> ], "8 matches " ],
            nbt[ "ReadCells", <| "cells" -> "c1, -" |> ],
            nbt[ "ReadCells", <| "cells" -> "c1-c2-c3" |> ],
            nbt[ "SearchNotebook", <| "query" -> "i", "cells" -> "[]" |> ]
        }
    ],
    {
        { "c1", "c2", "c3", "c5" },
        { "c4", "c6" },
        { "c1", "c2", "c6" },
        nbtNoCell[ "abcdef11 (\"Hamiltonian Mechanics\")", "abcdef11" ],
        True,
        True,
        "\"-\" in the parameter cells is not a cell id or a range of two ids such as c10-c20.",
        "\"c1-c2-c3\" in the parameter cells is not a cell id or a range of two ids such as c10-c20.",
        "The parameter cells names no cell (\"[]\"): give ids and ranges, e.g. \"c3, c10-c20\", or leave it out for all cells."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ReadCells-Cells"
]

(* A result shows the cells that fit into $readBudget (at least one), and says where the rest starts. The body of a
   long cell is cut, and the tag says so, unless full is true. *)
VerificationTest[
    nbtWithFE @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$readBudget = 60, Wolfram`Chatbook`Tools`NotebookTools`Private`$cellLength = 30 },
        {
            nbt[ "ReadCells" ],
            nbt[ "ReadCells", <| "cells" -> "c2" |> ],
            nbt[ "ReadCells", <| "cells" -> "c2", "full" -> True |> ]
        }
    ],
    {
        "<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>\n\n[Not shown: c2 and the 4 cells after it. Read them with ReadCells, cells \"c2-c6\".]",
        _String? (StringStartsQ[ #, "<cell id='c2' style='Text' CellTags='intro' truncated='true'>\nThe **simple" ] && StringLength @ # < StringLength @ $nbtText2 &),
        $nbtText2
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ReadCells-Limits"
]

(* GetOutline gives a line for each cell, and long notebooks in parts *)
VerificationTest[
    nbtWithFE @ { nbt[ "GetOutline" ], nbt[ "GetOutline", <| "offset" -> 4, "limit" -> 2 |> ], nbt[ "GetOutline", <| "offset" -> 7 |> ] },
    {
        "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells (id, style, start of content):\nc1 (Title) Hamiltonian Mechanics\nc2 (Text) The **simple** pendulum, see [the docs](https://www.wolfram.com).\nc3 (Input) H = <RawBoxes>FractionBox[SuperscriptBox[\"p\", \"2\"], RowBox[{\"2\", \" \", \"m\"}]]</Ra\[Ellipsis]\nc4 (Output) 42\nc5 (Section) Equations of motion\nc6 (Input) f[x]",
        "abcdef11 (\"Hamiltonian Mechanics\"), 6 cells (id, style, start of content):\nc4 (Output) 42\nc5 (Section) Equations of motion\n[Cells 4-5 of 6. GetOutline with offset 6 gives the next ones.]",
        "The offset 7 is past the last cell: abcdef11 has 6 cells."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-GetOutline"
]

(* SearchNotebook finds text in the bodies as ReadCells shows them: a literal string or a regular expression, in all
   cells or in some. The note on the matches beyond the limit names the cells that have them. *)
VerificationTest[
    nbtWithFE @ {
        nbt[ "SearchNotebook", <| "query" -> "pendulum" |> ],
        nbt[ "SearchNotebook", <| "query" -> "^[a-z]\\[", "regex" -> True |> ],
        nbt[ "SearchNotebook", <| "query" -> "i", "styles" -> "section, Title", "limit" -> 2 |> ],
        nbt[ "SearchNotebook", <| "query" -> "i", "cells" -> "c5-c6", "styles" -> { "Section" } |> ],
        nbt[ "SearchNotebook", <| "query" -> "^[a-z]\\[" |> ],
        nbt[ "SearchNotebook", <| "query" -> "(", "regex" -> True |> ],
        nbt[ "SearchNotebook", <| "query" -> "" |> ]
    },
    {
        "1 match for \"pendulum\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc2 (Text) 1:16: The **simple** pendulum, see [the docs](https://www.wolfram.com).",
        "1 match for \"^[a-z]\\[\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc6 (Input) 1:1: f[x]",
        "5 matches for \"i\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc1 (Title) 1:4: Hamiltonian Mechanics\nc1 (Title) 1:9: Hamiltonian Mechanics\n[These are the first 2. The other 3 are in c1, c5: limit shows more, and cells and styles narrow a search.]",
        "2 matches for \"i\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc5 (Section) 1:6: Equations of motion\nc5 (Section) 1:17: Equations of motion",
        "No matches for \"^[a-z]\\[\" in abcdef11 (\"Hamiltonian Mechanics\").",
        "\"(\" is not a valid regular expression.",
        "The parameter query is missing or empty."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SearchNotebook"
]

(* A cell that the user excluded from chats (by its settings or its style, as in the notebook context) is not shown,
   and the result says how many were left out. A search does not find it, and it is not edited, moved or deleted: the
   message names it with its notebook (GH#2016). A new cell can still be placed next to it. *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
            { "u1", Cell[ "A title", "Title" ] },
            { "u2", Cell[ "A private note", "Text", TaggingRules -> <| "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |> |> ] },
            { "u3", Cell[ "Another private note", "Text", "ChatExcluded" ] },
            { "u4", Cell[ "Some text", "Text" ] }
        } |> },
        {
            nbt[ "ReadCells" ],
            nbt[ "ReadCells", <| "cells" -> "c2" |> ],
            nbt[ "GetOutline" ],
            nbt[ "OpenNotebook", <| "notebook" -> "abcdef11" |> ] === "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 4 cells.\n\n" <> nbt[ "ReadCells" ],
            nbt[ "SearchNotebook", <| "query" -> "private" |> ],
            nbt[ "SearchNotebook", <| "query" -> "text" |> ],
            nbtEditCell[ "c2", "private" -> "public" ],
            nbtWriteCells[ "<cell id='c3'>\nA public note\n</cell>" ] === nbtWriteCells[ "<cell id='c3' before='c1'/>" ] === nbtWriteCells[ "<cell id='c3' delete='true'/>" ],
            nbtWriteCells[ "<cell id='c3' delete='true'/>" ],
            { $nbtWrites, Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots },
            nbtWriteCells[ "<cell style='Text' after='c2'>\nNew text\n</cell>" ],
            First /@ nbtCells @ $nbtCount
        }
    ],
    {
        "<cell id='c1' style='Title'>\nA title\n</cell>\n\n<cell id='c4' style='Text'>\nSome text\n</cell>\n\n[2 cells that the user excluded from AI chats are left out.]",
        "[1 cell that the user excluded from AI chats is left out.]",
        "abcdef11 (\"Hamiltonian Mechanics\"), 4 cells (id, style, start of content):\nc1 (Title) A title\nc4 (Text) Some text\n[2 cells that the user excluded from AI chats are left out.]",
        True,
        "No matches for \"private\" in abcdef11 (\"Hamiltonian Mechanics\").\n[2 cells that the user excluded from AI chats are left out.]",
        "1 match for \"text\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc4 (Text) 1:6: Some text\n[2 cells that the user excluded from AI chats are left out.]",
        "c2 of abcdef11 (\"Hamiltonian Mechanics\") is a cell that the user excluded from AI chats, so it is not read or changed. Nothing was written.",
        True,
        "c3 of abcdef11 (\"Hamiltonian Mechanics\") is a cell that the user excluded from AI chats, so it is not read or changed. Nothing was written.",
        { { }, <| |> },
        "Wrote to abcdef11: new c5 (Text) after c2.",
        { "A title", "A private note", "New text", "Another private note", "Some text" }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ExcludedCells"
]

(* Reading a long notebook converts the cells that a result shows (cellText), and the one after them that shows that
   the result is full, not every cell: ReadCells converts no more, and OpenNotebook on a notebook that does not fit into
   one result converts those or the cells of its outline, whichever reach further. The notes still count among all the
   cells: the cells not shown, and the excluded cells (c3 is among the shown cells and c12 is not). *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> Table[
                {
                    "u" <> ToString @ i,
                    Switch[ i,
                        3,  Cell[ "Cell 3", "Text", TaggingRules -> <| "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |> |> ],
                        12, Cell[ "Cell 12", "Text", "ChatExcluded" ],
                        _,  Cell[ "Cell " <> ToString @ i, "Text" ]
                    ]
                },
                { i, 30 }
            ] |>
        },
        Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`NotebookTools`Private`cellText },
            PrependTo[
                DownValues @ Wolfram`Chatbook`Tools`NotebookTools`Private`cellText,
                HoldPattern @ Wolfram`Chatbook`Tools`NotebookTools`Private`cellText[ __ ] /; ($nbtConverted++; False) :> Null
            ];
            Module[ { counted },
                (* a result with the $readBudget budget and the $outlineLimit outline, and how many cells were
                   converted for it *)
                counted[ budget_Integer, outline_Integer, args__ ] := Block[
                    {
                        Wolfram`Chatbook`Tools`NotebookTools`Private`$readBudget   = budget,
                        Wolfram`Chatbook`Tools`NotebookTools`Private`$outlineLimit = outline,
                        $nbtConverted = 0
                    },
                    { nbt @ args, $nbtConverted }
                ];
                (* a cell is 44 or 46 characters with the line between cells, so the first 5 cells fill 220 exactly *)
                {
                    counted[ 220, 8, "ReadCells" ],
                    counted[ 220, 8, "ReadCells", <| "cells" -> "c28-c30" |> ],
                    counted[ 30, 8, "ReadCells", <| "cells" -> "c10-c30" |> ],
                    counted[ 220, 8, "OpenNotebook", <| "notebook" -> "abcdef11" |> ],
                    counted[ 220, 3, "OpenNotebook", <| "notebook" -> "abcdef11" |> ]
                }
            ]
        ]
    ],
    {
        (* the 5 cells that fit and c7 *)
        {
            "<cell id='c1' style='Text'>\nCell 1\n</cell>\n\n<cell id='c2' style='Text'>\nCell 2\n</cell>\n\n<cell id='c4' style='Text'>\nCell 4\n</cell>\n\n<cell id='c5' style='Text'>\nCell 5\n</cell>\n\n<cell id='c6' style='Text'>\nCell 6\n</cell>\n\n[Not shown: c7 and the 22 cells after it. Read them with ReadCells, cells \"c7-c30\".]\n\n[2 cells that the user excluded from AI chats are left out.]",
            6
        },
        (* all of them, since they fit *)
        {
            "<cell id='c28' style='Text'>\nCell 28\n</cell>\n\n<cell id='c29' style='Text'>\nCell 29\n</cell>\n\n<cell id='c30' style='Text'>\nCell 30\n</cell>",
            3
        },
        (* one cell is shown even if it does not fit *)
        {
            "<cell id='c10' style='Text'>\nCell 10\n</cell>\n\n[Not shown: c11 and the 18 cells after it. Read them with ReadCells, cells \"c11-c30\".]\n\n[1 cell that the user excluded from AI chats is left out.]",
            1
        },
        (* the cells of the outline, c1-c8 *)
        {
            "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 30 cells. They do not fit into one result, so this is an outline (id, style, start of content):\nc1 (Text) Cell 1\nc2 (Text) Cell 2\nc4 (Text) Cell 4\nc5 (Text) Cell 5\nc6 (Text) Cell 6\nc7 (Text) Cell 7\nc8 (Text) Cell 8\n[1 cell that the user excluded from AI chats is left out.]\n[Cells 1-8 of 30. GetOutline with offset 9 gives the next ones.]",
            7
        },
        (* the 5 cells that fit and c7, which include the cells of the outline *)
        {
            "abcdef11 (\"Hamiltonian Mechanics\"): an open notebook, 30 cells. They do not fit into one result, so this is an outline (id, style, start of content):\nc1 (Text) Cell 1\nc2 (Text) Cell 2\n[1 cell that the user excluded from AI chats is left out.]\n[Cells 1-3 of 30. GetOutline with offset 4 gives the next ones.]",
            6
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-LongNotebook-GH#1913"
]

(* A regular expression that backtracks too much makes the engine give up in a cell (RegularExpression::maxrec). No
   message is printed, the matches found before that place are kept, and a note names the cell, since a match there
   may be missed. *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
            { "u1", Cell[ "A title", "Title" ] },
            { "u2", Cell[ "needle\n" <> StringRepeat[ "a", 6000 ] <> "b and the word needle", "Text" ] },
            { "u3", Cell[ "another needle here", "Text" ] }
        } |> },
        {
            nbt[ "SearchNotebook", <| "query" -> "(a|aa)*needle|needle", "regex" -> True |> ],
            nbt[ "SearchNotebook", <| "query" -> "(a|aa)*zzz", "regex" -> True |> ]
        }
    ],
    {
        "2 matches for \"(a|aa)*needle|needle\" in abcdef11 (\"Hamiltonian Mechanics\") (id (style) line:column: the line):\nc2 (Text) 1:1: needle\nc3 (Text) 1:9: another needle here\n[The regular expression is too complex to search all of c2, so a match there may be missed. Use a simpler regular expression.]",
        "No matches for \"(a|aa)*zzz\" in abcdef11 (\"Hamiltonian Mechanics\").\n[The regular expression is too complex to search all of c2, so a match there may be missed. Use a simpler regular expression.]"
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SearchNotebook-RegexLimit-GH#1909"
]

(* A cell has one id in a chat: the notebook context (withNotebookCellSyntax on the user's notebook) and the tools (on
   a snapshot of it) give the same id to the same cell, and a cell that either sees later gets the next number *)
VerificationTest[
    nbtWithFE @ Module[ { context },
        context[ uuid_String ] := Wolfram`Chatbook`Common`withNotebookCellSyntax[
            $nbtSource,
            CellToString @ Cell[ "Some text", "Text", CellObject -> CellObject[ uuid, "another instance" ] ]
        ];
        {
            context[ "u5" ],
            context[ "new-in-the-notebook" ],
            nbtWriteCells @ $nbtNew,
            context[ "another-new-one" ],
            StringCases[ nbt[ "GetOutline" ], StartOfLine ~~ id: ("c" ~~ DigitCharacter..) ~~ " " :> id ]
        }
    ],
    {
        "<cell id='c5' style='Text'>\nSome text\n</cell>",
        "<cell id='c7' style='Text'>\nSome text\n</cell>",
        "Wrote to abcdef11: new c8 (Text) at the end.",
        "<cell id='c9' style='Text'>\nSome text\n</cell>",
        { "c1", "c2", "c3", "c4", "c5", "c6", "c8" }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SharedCellIDs"
]

(* The ids of a notebook are kept for each chat, for the $maxCellTables pairs of chat and notebook that were used
   last *)
VerificationTest[
    nbtWithFE @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$maxCellTables = 2 },
        Module[ { id },
            id[ chat_String, uuid_String ] := nbtChat[
                chat,
                Wolfram`Chatbook`Common`withNotebookCellSyntax[ $nbtSource, Wolfram`Chatbook`Common`$cellIDFunction @ CellObject[ uuid, "i" ] ]
            ];
            {
                id[ "chat-1", "x" ], id[ "chat-1", "y" ], id[ "chat-2", "u2" ], id[ "chat-1", "y" ], id[ "chat-3", "z" ],
                (* chat-1 was used after chat-2, so its ids are kept, and those of chat-2 are not: *)
                id[ "chat-1", "y" ], id[ "chat-2", "y" ],
                Length @ Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables
            }
        ]
    ],
    { "c7", "c8", "c2", "c8", "c7", "c8", "c7", 2 },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-CellTables"
]

(* A notebook that shows the changes of a comparison has CellDiff's tags and options on the cells that show a change.
   They are not the user's: the tag of a cell does not have them. *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
            { "u1", Cell[ "Changed text", "Text", CellTags -> { "intro", "NotebookDiff" }, CellDiffOptions -> { "ViewMode" -> "Lines" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Old", "Text" ] ] ] },
            { "u2", Cell[ "", "Text", CellTags -> { "NotebookDiff", "NotebookDiffDeleted" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Deleted", "Text" ] ] ] },
            { "u3", Cell[ "Inserted", "Text", CellTags -> { "NotebookDiff", "NotebookDiffInserted" }, Background -> Red ] },
            { "u4", Cell[ "Tagged", "Text", CellTags -> { "a", "b" } ] }
        } |> },
        nbt[ "ReadCells" ]
    ],
    "<cell id='c1' style='Text' CellTags='intro'>\nChanged text\n</cell>\n\n<cell id='c2' style='Text'>\n\n</cell>\n\n<cell id='c3' style='Text' options='Background -> RGBColor[1, 0, 0]'>\nInserted\n</cell>\n\n<cell id='c4' style='Text' CellTags='a,b'>\nTagged\n</cell>",
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ReadCells-DiffOptions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*EditInCell*)

(* EditInCell replaces text in the body of a cell and gives the cell as it now reads. The cell is replaced as a
   whole, with its ExpressionUUID, so it keeps its id, and what the edit leaves alone is the boxes that it was. *)
VerificationTest[
    nbtWithFE @ {
        nbtEditCell[ "c2", "pendulum" -> "*ideal* pendulum" ],
        nbtCells[ ][[ 2 ]],
        $nbtWrites
    },
    {
        "Edited c2 of abcdef11. It now reads:\n<cell id='c2' style='Text' CellTags='intro'>\nThe **simple** *ideal* pendulum, see [the docs](https://www.wolfram.com).\n</cell>",
        Cell[ TextData @ { "The ", $nbtBold, " ", StyleBox[ "ideal", FontSlant -> Italic ], " pendulum, see ", $nbtLink, "." }, "Text", CellTags -> "intro" ],
        { { { "Replace", "u2", Cell[ _TextData, "Text", CellTags -> "intro", ExpressionUUID -> "u2" ] } } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell"
]

(* Code is tokenized again, and a box that the edit leaves alone stays the box that it was. Several edits apply in
   order, each as often as its count says. *)
VerificationTest[
    nbtWithFE[
        nbt[ "EditInCell", <| "cell" -> "c3", "edits" -> { <| "oldText" -> " - g", "newText" -> " + z + z" |>, <| "oldText" -> "z", "newText" -> "V[q]", "count" -> 2 |> } |> ];
        nbtCells[ ][[ 3 ]]
    ],
    Cell[
        BoxData @ RowBox @ { "H", "=", RowBox @ { FractionBox[ SuperscriptBox[ "p", "2" ], RowBox @ { "2", " ", "m" } ], "+", RowBox @ { "V", "[", "q", "]" }, "+", RowBox @ { "V", "[", "q", "]" } } },
        "Input",
        CellLabel -> "In[1]:="
    ],
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell-Code"
]

(* The edits apply all or none: text that does not occur, or not as often as count says, leaves the cell as it was.
   The content of a generated cell is not edited: the message says what to do with one. *)
VerificationTest[
    nbtWithFE[
        {
            nbtEditCell[ "c2", { "simple" -> "easy", "Pendulum" -> "x" } ],
            nbtEditCell[ "c2", "e" -> "E" ],
            nbtEditCell[ "c2", "" -> "x" ],
            nbtEditCell[ "c9", "a" -> "b" ],
            StringContainsQ[ nbtEditCell[ "-1", "a" -> "b" ], "has no cell \"-1\"" ],
            nbt[ "EditInCell", <| "cell" -> "c2", "edits" -> { } |> ],
            nbtEditCell[ "c4", "42" -> "43" ],
            nbtEditCell[ "c2", "a\n</cell>\n<cell style='Text'>\nb" -> "x" ],
            $nbtWrites
        }
    ],
    {
        "The oldText \"Pendulum\" does not occur in the content of c2 of abcdef11 (\"Hamiltonian Mechanics\"). Copy it exactly from ReadCells. Nothing was written.",
        "The oldText \"e\" occurs 6 times in the content of c2 of abcdef11 (\"Hamiltonian Mechanics\"), not 1. It also matches inside longer names: make it longer to change only some of them, or give count 6 to change all. Nothing was written. The places (line:column and the text there): 1:3 The **simpl | 1:12  **simple** pendu | 1:17 mple** pendulum,  | 1:27 dulum, see [the d | 1:28 ulum, see [the do | 1:33  see [the docs](h",
        "Edit 1 has no oldText. To insert text, give the text next to it as oldText and both as newText.",
        nbtNoCell[ "abcdef11 (\"Hamiltonian Mechanics\")", "abcdef11" ],
        True,
        "The parameter edits must be a list of edits {oldText, newText, count}, e.g. [{\"oldText\": \"a\", \"newText\": \"b\"}].",
        "c4 of abcdef11 (\"Hamiltonian Mechanics\") is a generated cell (an output, a message, a print): its content is not written as text. Write its Input cell with evaluate: true, which replaces its outputs. A tag without content moves a generated cell as it is (<cell id='c48' after='c47'/>) or deletes it (<cell id='c48' delete='true'/>). Nothing was written.",
        "The oldText \"a\n</cell>\n<cell style='Text'>\nb\" does not occur in the content of c2 of abcdef11 (\"Hamiltonian Mechanics\"). Copy it exactly from ReadCells. Nothing was written.",
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell-Errors"
]

(* EditInCell's errors name the notebook of the cell as the model can give it, so a model that left out notebook can
   tell that it read the text in another notebook. A snapshot that stays open is named by its handle. *)
VerificationTest[
    nbtWithFE @ {
        nbtEditCell[ "c1", "Another" -> "One more" ],
        nbtEditCell[ "c1", "Another" -> "One more", "notebook" -> "12345678" ],
        nbtEditCell[ "c1", "Another" -> "x", "notebook" -> "12345678" ]
    },
    {
        "The oldText \"Another\" does not occur in the content of c1 of abcdef11 (\"Hamiltonian Mechanics\"). Copy it exactly from ReadCells. Nothing was written.",
        "Edited c1 of 12345678. It now reads:\n<cell id='c1' style='Text'>\nOne more notebook\n</cell>",
        "The oldText \"Another\" does not occur in the content of c1 of 12345678 (\"Other\"). Copy it exactly from ReadCells. Nothing was written."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell-ErrorNamesNotebook-GH#1964"
]

(* An editing call that makes a snapshot and fails closes it again, and its handle was never given to the model. So
   its error names the notebook as the model can give it: the id of an open notebook, also for a guessed handle, or a
   .nb file that is not open by its whole name. The name that the error gives reads that notebook. A snapshot that
   stays open is named by its handle. *)
VerificationTest[
    nbtWithFE @ Module[ { dir, file, other, fileError, named },
        (* a whole name longer than quoted keeps *)
        dir   = CreateDirectory @ FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] };
        file  = ExpandFileName @ FileNameJoin @ { dir, "nbt-" <> CreateUUID[ ] <> ".nb" };
        named = First @ StringCases[ #, "GetOutline with notebook " ~~ name__ ~~ " gives the current ids." :> name ] &;
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            $nbtSources[ file ] = $nbtSourceCells;
            other     = nbtEditCell[ "c9", "a" -> "b", "notebook" -> "12345678" ];
            fileError = nbtEditCell[ "c9", "a" -> "b", "notebook" -> file ];
            {
                other,
                nbtWriteCells[ "<cell style='Text' after='c9'>\nx\n</cell>", "notebook" -> "12345678" ],
                nbtEditCell[ "c9", "a" -> "b", "notebook" -> "s1" ],
                fileError === nbtNoCell[ "\"" <> file <> "\" (\"" <> FileNameTake @ file <> "\")", "\"" <> file <> "\"" ],
                Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots,
                StringStartsQ[ nbt[ "GetOutline", <| "notebook" -> named @ other |> ], "12345678 (\"Other\"), 1 cells" ],
                nbtWriteCells[ $nbtNew, "notebook" -> "12345678" ];
                nbtEditCell[ "c9", "a" -> "b", "notebook" -> "12345678" ],
                StringStartsQ[
                    nbt[ "GetOutline", <| "notebook" -> named @ fileError |> ],
                    "Opened s1 (\"" <> FileNameTake @ file <> "\"), a snapshot of the notebook.\n\ns1 (\"" <> FileNameTake @ file <> "\"), 6 cells"
                ]
            },
            DeleteDirectory[ dir, DeleteContents -> True ]
        ]
    ],
    {
        nbtNoCell[ "12345678 (\"Other\")", "12345678" ],
        nbtNoCell[ "12345678 (\"Other\")", "12345678" ],
        nbtNoCell[ "abcdef11 (\"Hamiltonian Mechanics\")", "abcdef11" ],
        True,
        { },
        True,
        nbtNoCell[ "12345678 (\"Other\")", "12345678" ],
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-UnknownCell-NewSnapshot-GH#1906"
]

(* An edit can't make two cells of one, and what cellsFromString refuses is not written *)
VerificationTest[
    nbtWithFE[
        {
            nbtEditCell[ "c1", "Hamiltonian" -> "A\n</cell>\nB" ],
            nbtEditCell[ "c1", "Hamiltonian" -> "A\n</cell>\n<cell style='Text'>\nB" ],
            nbtEditCell[ "c1", "Hamiltonian" -> "<RawBoxes>DynamicBox[ToBoxes[1]]</RawBoxes>" ],
            $nbtWrites
        }
    ],
    {
        _String? (StringStartsQ[ #, "A </cell> has no cell tag that it closes." ] && StringEndsQ[ #, " Nothing was written." ] &),
        "The edits put a cell tag into c1 of abcdef11 (\"Hamiltonian Mechanics\"), which is one cell. Write a < that is text as &lt; in text; in code, a cell tag can only be inside of a string or a comment. Nothing was written.",
        _String? (StringStartsQ[ #, "Cell c1 has <RawBoxes> that " ] && StringEndsQ[ #, " Nothing was written." ] &),
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell-Refused"
]

(* A </cell> in a string of code is content, as it is in WriteCells. Only the edited token changes, so the box around
   it stays. *)
VerificationTest[
    nbtWithFE[
        {
            nbtEditCell[ "c6", "x" -> "\"<row><cell>5</cell></row>\"" ],
            nbtCells[ ][[ 6 ]]
        }
    ],
    {
        _String? (StringStartsQ[ "Edited c6 of abcdef11. " ]),
        Cell[ BoxData @ RowBox @ { "f", "[", "\"<row><cell>5</cell></row>\"", "]" }, "Input", ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EditInCell-CellEndInString"
]

(* The notebook context shows the markers of a selection in a body. They are not content: an oldText that has them is
   matched without them, and the writer takes them out of new text. In a string of code that the model writes a
   marker is content, which is written. *)
VerificationTest[
    nbtWithFE[
        nbt[ "ReadCells" ];
        {
            nbtEditCell[ "c5", "<selection>Equations</selection> of" -> "Laws of<selection></selection>" ],
            nbtWriteCells[ "<cell id='c6'>\ns = \"<selection>\";<selection></selection>\n</cell>" ]; nbtCells[ ][[ 6 ]],
            nbtEditCell[ "c3", " - g" -> " - \"</selection>\"" ]; nbtCells[ ][[ 3, 1 ]]
        }
    ],
    {
        "Edited c5 of abcdef11. It now reads:\n<cell id='c5' style='Section'>\nLaws of motion\n</cell>",
        Cell[ BoxData @ RowBox @ { RowBox @ { "s", "=", "\"<selection>\"" }, ";" }, "Input" ],
        BoxData @ RowBox @ { "H", "=", RowBox @ { FractionBox[ SuperscriptBox[ "p", "2" ], RowBox @ { "2", " ", "m" } ], "-", "\"</selection>\"" } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SelectionMarkers"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*WriteCells*)

(* One call replaces content, changes attributes, makes new cells (after the cell before them in the text, where after
   or before says, or at the end), moves and deletes cells. An id is read as models write it. The result says where
   each run of new cells is. Only the cells that read differently afterwards are edits: a cell that is only moved is
   not. *)
VerificationTest[
    nbtWithFE @ {
        nbt[ "ReadCells", <| "cells" -> "c5" |> ];
        nbtWriteCells[ "
<cell id='c5'>
Equations of **motion**
</cell>
<cell style='Text'>
After the section.
</cell>

<cell id=\"C1\" style='Chapter' CellTags='top'/>
<cell id='#2' CellTags=''/>
<cell id='c4' delete='true'/>
<cell style='Item' before='c2'>
First
</cell>
<cell id='c6' after='c1'/>
<cell style='Text' after='c6'>
Right after the moved cell.
</cell>
<cell style='Input'>
1 + 1
</cell>
" ],
        nbtCells[ ],
        Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots[ "abcdef11", "Edits" ]
    },
    {
        "Wrote to abcdef11: changed c5, c1, c2; new c9 (Text), c10 (Input), c8 (Item) after c6; new c7 (Text) at the end; moved c6; deleted c4.",
        {
            Cell[ "Hamiltonian Mechanics", "Chapter", CellTags -> "top" ],
            Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "Input" ],
            Cell[ "Right after the moved cell.", "Text" ],
            Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ],
            Cell[ "First", "Item" ],
            Cell[ TextData @ { "The ", $nbtBold, " pendulum, see ", $nbtLink, "." }, "Text" ],
            Cell[ BoxData @ $nbtCode, "Input", CellLabel -> "In[1]:=" ],
            Cell[ TextData @ { "Equations of ", StyleBox[ "motion", FontWeight -> Bold ] }, "Section" ],
            Cell[ "After the section.", "Text" ]
        },
        { "u1", "u2", "u5" }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells"
]

(* Cells that name the same place keep the order of the text: new cells and moved ones, with the new cells without a
   place of their own that follow them. A cell placed after a cell with outputs comes after the outputs, also where
   the cell is only named, and a generated cell that is moved goes right after the cell. A cell that names itself as
   its place is told so. *)
VerificationTest[
    {
        nbtWithFE @ {
            nbtWriteCells[ "<cell style='Section' after='c1'>\nA\n</cell><cell style='Text' after='c1'>\nB\n</cell>\n<cell style='Text'>\nB2\n</cell>\n<cell id='c6' after='c1'/>\n<cell style='Item' after='c1'>\nC\n</cell>" ],
            nbtWriteCells[ "<cell style='Text' after='c3'>\nAfter the output\n</cell>\n<cell id='c3'/>\n<cell style='Text'>\nAlso after it\n</cell>" ],
            First /@ nbtCells[ ],
            nbtWriteCells[ "<cell id='c5' after='c5'/>" ]
        },
        nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ BoxData @ "x", "Input" ] },
                { "u2", Cell[ "printed", "Print" ] },
                { "u3", Cell[ BoxData @ "1", "Output" ] },
                { "u4", Cell[ "Some text", "Text" ] }
            } |> },
            nbtWriteCells[ "<cell id='c3' after='c1'/>\n<cell style='Text' after='c1'>\nNote\n</cell>" ];
            First /@ nbtCells[ ]
        ]
    },
    {
        {
            "Wrote to abcdef11: new c7 (Section), c8 (Text), c9 (Text) after c1; new c10 (Item) after c6; moved c6.",
            "Wrote to abcdef11: new c11 (Text), c12 (Text) after c4.",
            {
                "Hamiltonian Mechanics", "A", "B", "B2", BoxData @ RowBox @ { "f", "[", "x", "]" }, "C", _TextData, BoxData @ $nbtCode,
                BoxData[ "42" ], "After the output", "Also after it", "Equations of motion"
            },
            "c5 names itself as its place (after='c5'). To change a cell where it is, leave after out; to move it, name another cell. Nothing was written."
        },
        { BoxData[ "x" ], BoxData[ "1" ], "printed", "Note", "Some text" }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-Places"
]

(* What the result calls a cell that a tag rewrites and places: changed and moved if it gets another place, and only
   changed if it is at that place already, which then takes one write and no move. A cell that is named at the place
   that it has is not moved, and nothing is written. A cell that an earlier call deleted is told apart from an id
   that the notebook never had: a model that deletes a cell and writes it again elsewhere is told what to do instead.
   WriteCells' description says where math is $$...$$. *)
VerificationTest[
    nbtWithFE[
        nbt[ "ReadCells" ];
        {
            nbtWriteCells[ "<cell id='c1' delete='true'/>\n<cell id='c5' after='c4'>ONE</cell>" ],
            $nbtWrites,
            nbtWriteCells[ "<cell id='c6' before='c2'>\ng[x]\n</cell>" ],
            First /@ nbtCells[ ],
            nbtWriteCells[ "<cell id='c5' after='c4'/><cell id='c2' before='c3'/>" ],
            Length @ $nbtWrites,
            nbtWriteCells[ "<cell id='c1' style='Title' before='c2'>\nHamiltonian Mechanics\n</cell>" ],
            nbt[ "ReadCells", <| "cells" -> "c1, c2" |> ],
            nbtWriteCells[ "<cell id='c9'/>" ],
            StringContainsQ[ $nbtTools[ "WriteCells" ][ "Description" ], "In a text cell, math is $$...$$ (in a code cell it is code;" ]
        }
    ],
    {
        "Wrote to abcdef11: changed c5; deleted c1.",
        { { { "Delete", { "u1" } }, { "Replace", "u5", Cell[ "ONE", "Section", ExpressionUUID -> "u5" ] } } },
        "Wrote to abcdef11: changed c6; moved c6.",
        { BoxData @ RowBox @ { "g", "[", "x", "]" }, _TextData, BoxData @ $nbtCode, BoxData[ "42" ], "ONE" },
        $nbtNothing,
        2,
        "c1 is not in abcdef11 any more: an earlier call of this chat deleted it, with its content. If the cell is still needed, write it as a new cell (<cell style='...'>...</cell>, with after= or before= for its place). To move a cell, do not delete it: <cell id='c7' before='c2'/> moves it as it is.",
        "c1 is not in abcdef11 any more: an earlier call of this chat deleted it, with its content. If the cell is still needed, write it as a new cell (<cell style='...'>...</cell>, with after= or before= for its place). To move a cell, do not delete it: <cell id='c7' before='c2'/> moves it as it is.",
        nbtNoCell[ "abcdef11 (\"Hamiltonian Mechanics\")", "abcdef11" ],
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-ChangedMovedDeleted"
]

(* New cells have ids at once, and are read and written like the others *)
VerificationTest[
    nbtWithFE[
        nbt[ "WriteCells", <| "cells" -> "<cell style='Input'>\nx = 1\n</cell>" |> ];
        {
            nbt[ "ReadCells", <| "cells" -> "c7" |> ],
            nbtEditCell[ "c7", "1" -> "2" ];
            Last @ nbtCells[ ],
            Last[ $nbtWrites ][[ 1, 2 ]] === First[ $nbtWrites ][[ 1, 4, 1, -1, 2 ]]
        }
    ],
    {
        "<cell id='c7' style='Input'>\nx = 1\n</cell>",
        Cell[ BoxData @ RowBox @ { "x", "=", "2" }, "Input" ],
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-NewCellIDs"
]

(* Everything is converted before anything is written: one tag that is refused, and nothing is written. The message
   names the cell, and a new cell by the number of its tag in the text. Text outside of cell tags is refused too. *)
VerificationTest[
    nbtWithFE[
        nbt[ "ReadCells" ];
        {
            nbtWriteCells[ "<cell id='c1'>\nNew title\n</cell>\n<cell style='Text' color='red'>\nx\n</cell>" ],
            nbtWriteCells[ "<cell id='c1'>\nNew title\n</cell>\n<cell id='c2'>\nA \\!\\(\\*DynamicBox[1]\\)\n</cell>" ],
            nbtWriteCells[ "<cell id='c1'>\nNew title\n</cell>\n<cell id='c9'>\nx\n</cell>" ],
            nbtWriteCells[ "<cell id='c1' delete='true'/>\n<cell id='c1'>\nNew title\n</cell>" ],
            nbtWriteCells[ "<cell id='c1' delete='true'/>\n<cell style='Text' after='c1'>\nx\n</cell>" ],
            nbtWriteCells[ "<cell style='Text' delete='true'>\nx\n</cell>" ],
            nbtWriteCells[ "<cell id='c1'>\nNew title\n</cell>\n<cell style=Text>\nx\n</cell>" ],
            nbtWriteCells[ "<cell id='c1'>\nNew title\n</cell>\n\nSome text." ],
            nbtWriteCells[ " " ],
            $nbtWrites,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots
        }
    ],
    {
        "Cell tag 2 (a new cell) has the attribute color, which is not one of id, style, CellLabel, CellTags, options, after, before and delete. Nothing was written.",
        _String? (StringStartsQ[ #, "Cell c2 has linear syntax" ] && StringEndsQ[ #, " Nothing was written." ] &),
        nbtNoCell[ "abcdef11 (\"Hamiltonian Mechanics\")", "abcdef11" ],
        "c1 is written after this call deleted it. To move a cell, do not delete it: <cell id='c1' before='c5'/> (or after=) moves it with its content. Nothing was written.",
        "c1 is not in the notebook where after names it: this call deletes or moves it. Nothing was written.",
        "Cell tag 1 (a new cell) has delete, which needs the id of a cell. Nothing was written.",
        _String? (StringStartsQ[ #, "The text outside of cell tags has a cell tag that could not be read." ] && StringEndsQ[ #, " Nothing was written." ] &),
        _String? (StringStartsQ[ #, "The text outside of cell tags is not read (Some text.). Write each new cell as its own <cell style='...'> block" ] && StringEndsQ[ #, " Nothing was written." ] &),
        "The parameter cells is missing or empty.",
        { },
        <| |>
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-AllOrNothing"
]

(* Every tag is made from the cell as it was before the call, so a tag that writes a cell whose content or attributes
   an earlier tag of the call changed would undo that (by any spelling of the id), and a body that reads as the cell
   did would be dropped: the call is refused and nothing is written. A tag that only names the cell can follow, and a
   cell that a tag only moved can still be changed. *)
VerificationTest[
    nbtWithFE[
        nbt[ "ReadCells" ];
        {
            nbtWriteCells[ "<cell id='c2' style='Text'>\nNew intro.\n</cell>\n<cell id='c2' after='c4'/>" ],
            nbtWriteCells[ "<cell id='c2' style='Text'>\nNew intro.\n</cell>\n<cell id='c2' CellTags='x'/>" ],
            nbtWriteCells[ "<cell id='c2' CellTags='x'/>\n<cell id='c2' style='Item'/>" ],
            nbtWriteCells[ "<cell id='c2' CellTags='x'/>\n<cell id='2' style='Item'/>" ],
            nbtWriteCells[ "<cell id='c2' after='c4' CellTags='x'/>\n<cell id='c2' style='Text'>\nNew intro.\n</cell>" ],
            nbtWriteCells[ "<cell id='c2' style='Text'>\nNew intro.\n</cell>\n" <> $nbtText2 ],
            $nbtWrites,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots,
            nbtWriteCells[ "<cell id='c2' style='Text'>\nNew intro.\n</cell>\n<cell id='c2'/>" ],
            nbtWriteCells[ "<cell id='c2' after='c4'/>\n<cell id='c2' style='Text' CellTags='x'>\nNewer intro.\n</cell>" ],
            nbtCells[ $nbtCount ][[ 4 ]]
        }
    ],
    {
        Sequence @@ ConstantArray[
            "c2 has more than one tag that writes it. Each tag starts from the cell as it was before the call, so the \
later one would undo the earlier change. Write one tag for it with all of its changes: content, attributes, and \
after= or before= to move it. Nothing was written.",
            6
        ],
        { },
        <| |>,
        "Wrote to abcdef11: changed c2.",
        "Wrote to abcdef11: changed c2; moved c2.",
        Cell[ TextData @ { "Newer intro." }, "Text", CellTags -> "x" ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-RepeatedID-GH#1902"
]

(* The content of a generated cell is not written as text, also not that of a new one or of a cell that the tag makes
   one. It can be moved, deleted and given tags. *)
VerificationTest[
    nbtWithFE[
        {
            StringStartsQ[ nbtWriteCells[ "<cell id='c4'>\n43\n</cell>" ], "c4 is a generated cell (an output, a message, a print): its content is not written as text." ],
            StringStartsQ[ nbtWriteCells[ "<cell style='Output'>\n43\n</cell>" ], "Cell tag 1 (a new cell) is a generated cell " ],
            nbt[ "ReadCells" ]; StringStartsQ[ nbtWriteCells[ "<cell id='c5' style='Print, Extra'>\nprinted\n</cell>" ], "c5 is a generated cell " ],
            $nbtWrites,
            nbtWriteCells[ "<cell id='c4' CellTags='result' after='c6'/>" ],
            Last @ nbtCells @ $nbtCount
        }
    ],
    {
        True,
        True,
        True,
        { },
        "Wrote to abcdef11: changed c4; moved c4.",
        Cell[ BoxData @ "42", "Output", CellLabel -> "Out[1]=", CellTags -> "result" ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-GeneratedCells"
]

(* A cell that is written as it reads is left alone: it is not written, and it is not an edit that the user is shown.
   The text can be taken from a reading tool as it is. *)
VerificationTest[
    nbtWithFE @ {
        nbt[ "WriteCells", <| "cells" -> nbt[ "ReadCells", <| "cells" -> "c2, c3" |> ] <> "\n<cell id='c5'/>" |> ],
        $nbtWrites,
        nbtShow[ ]; $nbtShown
    },
    { $nbtNothing, { }, { } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-Unchanged"
]

(* What reading recorded is kept for each cell: two cells whose text reads the same and is different boxes are both
   written back as the boxes that they were *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
            { "u1", Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> "Bold" ], " here" }, "Text" ] },
            { "u2", Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> Bold ], " there" }, "Text" ] }
        } |> },
        nbt[ "ReadCells" ];
        nbt[ "WriteCells", <| "cells" -> "<cell id='c1'>\nA **word** here.\n</cell>\n<cell id='c2'>\nA **word** there.\n</cell>" |> ];
        nbtCells[ ]
    ],
    {
        Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> "Bold" ], " here." }, "Text" ],
        Cell[ TextData @ { "A ", StyleBox[ "word", FontWeight -> Bold ], " there." }, "Text" ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-OriginalsPerCell"
]

(* The content of a cell is replaced only if the chat has been given all of it: by ReadCells, by the result of an
   edit, or by the notebook context, but not by a body that was cut, an outline or a search. A tag without a body
   needs nothing, and a cell that the chat wrote is known to it. *)
VerificationTest[
    nbtWithFE @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$cellLength = 30 },
        Module[ { write },
            write[ id_String ] := nbtWriteCells[ "<cell id='" <> id <> "'>\nNew content\n</cell>" ];
            {
                nbt[ "GetOutline" ]; nbt[ "SearchNotebook", <| "query" -> "Equations" |> ]; write[ "c5" ],
                { StringContainsQ[ nbt[ "ReadCells", <| "cells" -> "c2" |> ], "truncated='true'" ], StringStartsQ[ write[ "c2" ], "c2 has not been shown whole" ] },
                nbt[ "ReadCells", <| "cells" -> "c2", "full" -> True |> ]; write[ "c2" ],
                nbtWriteCells[ "<cell id='c1' CellTags='t'/>\n<cell id='c6' before='c1'/>\n<cell id='c4' delete='true'/>\n" <> $nbtNew ],
                nbtEditCell[ "c5", "motion" -> "rest" ]; write[ "c5" ],
                write[ "c7" ],
                (* what the notebook context gives: c3 whole, and c1 cut *)
                Wolfram`Chatbook`Common`withNotebookCellSyntax[ $nbtSource, "<notebook>\n<cell id='c3' style='Input'>\nx\n</cell>\n\n<cell id='c1' style='Title' truncated='true'>\nHam\n</cell>\n</notebook>" ];
                { write[ "c3" ], StringStartsQ[ write[ "c1" ], "c1 has not been shown whole" ] }
            }
        ]
    ],
    {
        "c5 has not been shown whole in this chat (only cut, or as a line of an outline or a search), so its content is not replaced: read it with ReadCells first (full: true shows a long cell whole), or change a part of it with EditInCell. Nothing was written.",
        { True, True },
        "Wrote to abcdef11: changed c2.",
        "Wrote to abcdef11: changed c1; new c7 (Text) after c6; moved c6; deleted c4.",
        "Wrote to abcdef11: changed c5.",
        "Wrote to abcdef11: changed c7.",
        { "Wrote to abcdef11: changed c3.", True }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-SeenCells"
]

(* A cell that is not editable is not changed, moved or deleted, and one that is only not deletable is changed in its
   place, but not moved or deleted: nothing of a call that does so is written, and the message names the notebook and the
   cells (GH#2016). A generated cell that is not editable by its style (a message) is no locked cell, unless it is not
   deletable either. A tag that only names a locked cell is fine. *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtSources = <| $nbtSource -> {
            { "u1", Cell[ "A function", "Title" ] },
            { "u2", Cell[ "Documentation", "Section", Deletable -> False ] },
            { "u3", Cell[ "Locked text", "Text", Editable -> False ] },
            { "u4", Cell[ BoxData @ "\"A message\"", "Message", "MSG", Editable -> False ] },
            { "u5", Cell[ "Some text", "Text" ] },
            { "u6", Cell[ BoxData @ "\"Checkboxes\"", "Output", Editable -> False, Deletable -> False ] }
        } |> },
        nbt[ "ReadCells" ];
        {
            nbtEditCell[ "c3", "Locked" -> "Other" ],
            nbtWriteCells[ "<cell id='c5'>\nOther text\n</cell>\n<cell id='c3' CellTags='t'/>\n<cell id='c2' after='c5'/>" ],
            StringStartsQ[ nbtWriteCells @ #, "Locked in abcdef11 (\"Hamiltonian Mechanics\"): " ] & /@ {
                "<cell id='c2' delete='true'/>",
                "<cell id='c2' after='c5'>\nDocs\n</cell>",
                "<cell id='c6' CellTags='t'/>"
            },
            { $nbtWrites, Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots },
            nbtWriteCells[ "<cell id='c2'>\nDocs\n</cell>\n<cell id='c4' delete='true'/>\n<cell id='c3'/>\n" <> $nbtNew ],
            nbt[ "ReadCells", <| "cells" -> "c2" |> ],
            nbtWriteCells[ "<cell id='c2' delete='true'/>" ]
        }
    ],
    {
        "Locked in abcdef11 (\"Hamiltonian Mechanics\"): c3. A cell that the user or the author of the notebook made not editable is not changed, moved or deleted. One that is only not deletable can be changed in its place, but not moved or deleted. Nothing was written.",
        "Locked in abcdef11 (\"Hamiltonian Mechanics\"): c3, c2. A cell that the user or the author of the notebook made not editable is not changed, moved or deleted. One that is only not deletable can be changed in its place, but not moved or deleted. Nothing was written.",
        { True, True, True },
        { { }, <| |> },
        "Wrote to abcdef11: changed c2; new c7 (Text) after c3; deleted c4.",
        "<cell id='c2' style='Section' options='Deletable -> False'>\nDocs\n</cell>",
        "Locked in abcdef11 (\"Hamiltonian Mechanics\"): c2. A cell that the user or the author of the notebook made not editable is not changed, moved or deleted. One that is only not deletable can be changed in its place, but not moved or deleted. Nothing was written."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-LockedCells"
]

(* A notebook that is locked (not editable, or not deletable) gets no new cell, also not after one of its cells:
   nothing of the call is written. *)
VerificationTest[
    nbtWithFE @ {
        Block[ { $nbtNotebookLocks = { False, True } }, nbtWriteCells @ $nbtNew ],
        Block[ { $nbtNotebookLocks = { True, False } }, nbtWriteCells[ "<cell id='c5' CellTags='t'/>\n<cell style='Text' after='c1'>\nNew text\n</cell>" ] ],
        { $nbtWrites, Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots }
    },
    {
        "\"Hamiltonian Mechanics\" is locked: the user or the author of the notebook made it not editable or not deletable, so no cell is added to it. Nothing was written.",
        "\"Hamiltonian Mechanics\" is locked: the user or the author of the notebook made it not editable or not deletable, so no cell is added to it. Nothing was written.",
        { { }, <| |> }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-LockedNotebook-GH#1903"
]

(* A write that the front end can't apply is an error. The snapshot that the call made is closed again, so the error
   names the notebook (GH#1906). *)
VerificationTest[
    nbtWithFE @ Block[ { $nbtWriteFails = True }, nbtWriteCells @ $nbtNew ],
    "The front end could not write all of it to abcdef11 (\"Hamiltonian Mechanics\"). ReadCells shows what it holds now.",
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-FrontEndFailure"
]

(* Folded code is written as an iconized expression, read as the same tag, and edited in it. Long iconized data is
   read as a link in the tag, and stays what it was when the code around it is edited (GH#2105). *)
VerificationTest[
    nbtWithFE @ With[ { data = ToBoxes @ Iconize[ Range[ 1000 ], "data" ] },
        Block[ { $nbtSources = <| $nbtSource -> { { "u1", Cell[ BoxData @ RowBox @ { "Total", "[", data, "]" }, "Input" ] } } |> },
            {
                nbtWriteCells[ "<cell style='Input'>\nPlot[Sin[x], {x, 0, 5}, <Iconize label='options'>PlotStyle -> Red, Filling -> Axis</Iconize>]\n</cell>" ],
                nbtEditCell[ "c2", "PlotStyle -> Red" -> "Frame -> True" ],
                Cases[ Last @ nbtCells[ ], InterpretationBox[ _, code_, ___ ] :> HoldComplete @ code, Infinity ],
                StringReplace[ nbtEditCell[ "c1", "Total" -> "Mean" ], "content-" ~~ WordCharacter.. -> "KEY" ],
                First @ nbtCells[ ] === Cell[ BoxData @ RowBox @ { "Mean", "[", data, "]" }, "Input" ]
            }
        ]
    ],
    {
        "Wrote to abcdef11: new c2 (Input) at the end.",
        "Edited c2 of abcdef11. It now reads:\n<cell id='c2' style='Input'>\nPlot[Sin[x], {x, 0, 5}, <Iconize label='options'>Frame -> True, Filling -> Axis</Iconize>]\n</cell>",
        { HoldComplete @ Sequence[ Frame -> True, Filling -> Axis ] },
        _String? (StringMatchQ[ ___ ~~ "\nMean[<Iconize label='data'>![{1, 2, " ~~ __ ~~ ", 1000}](expression://KEY)</Iconize>]\n</cell>" ]),
        True
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-WriteCells-Iconize-GH#2105"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Structured Notebooks*)

(* A small definition notebook of a resource function. Its sections with simple values are blocks (see
   StructuredNotebooks.wlt for their syntax). *)
VerificationTest[
    ClearAll[ nbtHeader, nbtCheckbox, nbtCheckboxes, nbtWithDefinition, nbtContent ];
    nbtHeader[ name_String, style_String ] := Cell[ name, style, CellTags -> { name, "TemplateCellGroup" }, Editable -> False, Deletable -> False ];
    nbtCheckbox[ name_String, checked_ ] := TemplateBox[ { CheckboxBox[ If[ checked, name, False ], { False, name } ], "\" \"", name }, "RowDefault" ];
    nbtCheckboxes[ images_, text_ ] := Cell[
        BoxData @ GridBox @ { { nbtCheckbox[ "Images", images ] }, { nbtCheckbox[ "Text", text ] } },
        "Output",
        CellTags -> { "Categories", "CheckboxCell" },
        Editable -> False
    ];

    $nbtDefinitionCells = {
        { "d1" , Cell[ "RotateWords", "Title", CellTags -> { "TemplateCell", "Title" }, Deletable -> False ] },
        { "d2" , nbtHeader[ "Usage", "Section" ] },
        { "d3" , Cell[ BoxData @ RowBox @ { "RotateWords", "[", StyleBox[ "string", "TI" ], "]" }, "UsageInputs" ] },
        { "d4" , nbtHeader[ "Keywords", "Subsection" ] },
        { "d5" , Cell[ "keyword 1", "Item", CellTags -> "DefaultContent" ] },
        { "d6" , nbtHeader[ "Categories", "Subsection" ] },
        { "d7" , nbtCheckboxes[ False, True ] },
        { "d8" , nbtHeader[ "Related Symbols", "Subsection" ] },
        { "d9" , Cell[ BoxData[ "RotateLeft" ], "RelatedSymbol" ] },
        { "d10", Cell[ BoxData[ "StringSplit" ], "RelatedSymbol" ] },
        { "d11", nbtHeader[ "Author Notes", "Section" ] },
        { "d12", Cell[ "A note.", "Text" ] }
    };

    nbtWithDefinition // Attributes = { HoldFirst };
    nbtWithDefinition[ eval_ ] := nbtWithFE[
        $nbtSources[ $nbtSource ] = $nbtDefinitionCells;
        $nbtType = "Function";
        eval
    ];

    (* The contents of the cells of the snapshot *)
    nbtContent[ ] := nbtCells[ ][[ All, 1 ]];,
    Null,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-Definitions"
]

(* A section takes the place of its header, and counts as one cell *)
VerificationTest[
    nbtWithDefinition @ { nbt[ "GetOutline" ], nbt[ "ReadCells", <| "cells" -> "c2-c3, Keywords, categories" |> ] },
    {
        "abcdef11 (\"Hamiltonian Mechanics\"), 8 cells (id, style, start of content):
Title (String) RotateWords
c2 (Section) Usage
c3 (UsageInputs) ``RotateWords[string]``
Keywords (Strings) (placeholder) keyword 1
Categories (Checkboxes) checked: Text
RelatedSymbols (Strings) RotateLeft | StringSplit
c11 (Section) Author Notes
c12 (Text) A note.",
        "<cell id='c2' style='Section'>
Usage
</cell>

<cell id='c3' style='UsageInputs'>
``RotateWords[string]``
</cell>

<cell id='Keywords' format='Strings' placeholder='true'>
keyword 1
</cell>

<cell id='Categories' format='Checkboxes'>
[ ] Images
[x] Text
</cell>"
    },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-Structured-Read"
]

(* A match is in a line of the block *)
VerificationTest[
    nbtWithDefinition @ nbt[ "SearchNotebook", <| "query" -> "Split" |> ],
    _String? (StringContainsQ[ "RelatedSymbols (Strings) 2:7: StringSplit" ]),
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-Search"
]

(* Only the cells of the lines that change are written, and the result says what a section holds then. The checkboxes of
   a locked cell can be changed. *)
VerificationTest[
    nbtWithDefinition @ {
        nbt[ "ReadCells", <| "cells" -> "all" |> ];
        nbtWriteCells @ "<cell id='Keywords'>
rotation
word order
</cell>
<cell id='Categories'>
[x] Images
</cell>
<cell id='RelatedSymbols'>
- RotateLeft
+ StringRiffle
</cell>
<cell id='Title'>
RotateText
</cell>
<cell after='Keywords' style='Text'>A new cell.</cell>",
        nbtContent[ ],
        nbtCells[ ][[ 9 ]],
        nbtWriteCells[ "<cell id='RelatedSymbols' delete='true'/>" ],
        nbtContent[ ]
    },
    {
        _String? (StringMatchQ[
            "Wrote to abcdef11: changed Keywords, Categories, RelatedSymbols, Title; new " ~~ __ ~~ " (Text) after Keywords.

Keywords is now: rotation | word order
Categories is now: checked: Images | Text
RelatedSymbols is now: StringRiffle | StringSplit
Title is now: RotateText"
        ]),
        {
            "RotateText", "Usage", _BoxData, "Keywords", "rotation", "word order", "A new cell.", "Categories", _BoxData, "Related Symbols",
            BoxData[ "StringRiffle" ], BoxData[ "StringSplit" ], "Author Notes", "A note."
        },
        nbtCheckboxes[ True, True ],
        "Wrote to abcdef11: changed RelatedSymbols.\n\nRelatedSymbols is now: (none)",
        {
            "RotateText", "Usage", _BoxData, "Keywords", "rotation", "word order", "A new cell.", "Categories", _BoxData, "Related Symbols",
            "Author Notes", "A note."
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-Write"
]

VerificationTest[
    nbtWithDefinition @ {
        nbt[ "ReadCells", <| "cells" -> "all" |> ];
        nbtEditCell[ "RelatedSymbols", "RotateLeft" -> "RotateRight" ],
        nbtEditCell[ "Categories", "[x] Text" -> "[ ] Text" ],
        nbtContent[ ][[ { 7, 9, 10 } ]]
    },
    {
        "Edited RelatedSymbols of abcdef11 (\"Hamiltonian Mechanics\"). RelatedSymbols is now: RotateRight | StringSplit",
        "Edited Categories of abcdef11 (\"Hamiltonian Mechanics\"). Categories is now: checked: (none)",
        { First @ nbtCheckboxes[ False, False ], BoxData[ "RotateRight" ], BoxData[ "StringSplit" ] }
    },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-Structured-EditInCell"
]

(* The name of a section as its header has it. An item that the user added since the model read the section is not lost. *)
VerificationTest[
    nbtWithDefinition @ {
        nbt[ "ReadCells", <| "cells" -> "all" |> ];
        nbtWriteCells[ "<cell id='Related Symbols'>\nStringSplit\n</cell>" ],
        With[ { nb = NotebookObject[ "snapshot-1" ] }, $nbtNotebooks[ nb ] = Insert[ $nbtNotebooks @ nb, { "d99", Cell[ BoxData[ "Range" ], "RelatedSymbol" ] }, 10 ] ];
        nbtWriteCells[ "<cell id='RelatedSymbols'>\nRotateLeft\n</cell>" ],
        nbtWriteCells[ "<cell id='RelatedSymbols'>\n+ RotateLeft\n</cell>" ]
    },
    {
        "Wrote to abcdef11: changed RelatedSymbols.\n\nRelatedSymbols is now: StringSplit",
        _? (StringContainsQ[ "RelatedSymbols has not been shown in this chat" ]),
        "Wrote to abcdef11: changed RelatedSymbols.\n\nRelatedSymbols is now: StringSplit | Range | RotateLeft"
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-NamesAndUserItems"
]

(* A result says what a section holds then, so the model has seen it *)
VerificationTest[
    nbtWithDefinition @ {
        nbtWriteCells[ "<cell id='RelatedSymbols'>\n+ Range\n</cell>" ],
        nbtWriteCells[ "<cell id='RelatedSymbols'>\nRange\nTable\n</cell>" ]
    },
    {
        "Wrote to abcdef11: changed RelatedSymbols.\n\nRelatedSymbols is now: RotateLeft | StringSplit | Range",
        "Wrote to abcdef11: changed RelatedSymbols.\n\nRelatedSymbols is now: Range | Table"
    },
    SameTest -> SameQ,
    TestID   -> "NotebookTools-Structured-WrittenIsSeen"
]

(* A section whose items are all excluded from chats is a cell that is excluded *)
VerificationTest[
    nbtWithDefinition[
        $nbtSources[ $nbtSource ] = $nbtDefinitionCells /. {
            Cell[ "RotateWords", "Title", a___ ] :> Cell[ "RotateWords", "Title", "ChatExcluded", a ],
            Cell[ "keyword 1", "Item", a___ ] :> Cell[ "keyword 1", "Item", "ChatExcluded", a ]
        };
        {
            nbt[ "ReadCells", <| "cells" -> "Title, c2, Keywords" |> ],
            nbtWriteCells[ "<cell id='Title'>\nRotateText\n</cell>" ],
            nbtWriteCells[ "<cell id='Keywords'>\n+ words\n</cell>" ],
            $nbtWrites
        }
    ],
    {
        "<cell id='c2' style='Section'>\nUsage\n</cell>\n\n[2 cells that the user excluded from AI chats are left out.]",
        _? (StringContainsQ[ "Title of abcdef11 (\"Hamiltonian Mechanics\") is a cell that the user excluded from AI chats" ]),
        _? (StringContainsQ[ "Keywords of abcdef11 (\"Hamiltonian Mechanics\") is a cell that the user excluded from AI chats" ]),
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-Excluded"
]

(* The user can reject the change of one item of a section *)
VerificationTest[
    Block[
        { Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables = <| { "chat", "nb" } -> <| "IDs" -> <| "u1" -> "Keywords", "u2" -> "c2" |> |> |> },
        Wolfram`Chatbook`Tools`NotebookTools`Private`userChangesText[
            { "chat", "nb" },
            <| "Kind" -> "Inserted", "Resolution" -> "Rejected", "UUID" -> #, "Of" -> # |> & /@ { "u1", "u2" }
        ]
    ],
    _? (StringStartsQ[ "The user rejected these changes that your calls made: the insertion of a line of Keywords (it is gone); the insertion of c2 (it is gone)." ]),
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-RejectedItem"
]

(* A link that another cell has in a cell of its own is a plain link in the Links section *)
VerificationTest[
    With[
        {
            note = Cell[
                TextData @ {
                    "See also ",
                    Cell[
                        BoxData @ ButtonBox[
                            "Knots",
                            BaseStyle  -> "Hyperlink",
                            ButtonData -> { URL[ "https://example.com/knots" ], None },
                            ButtonNote -> "https://example.com/knots"
                        ],
                        "InlineFormula"
                    ]
                },
                "Text"
            ]
        },
        nbtWithDefinition[
            $nbtSources[ $nbtSource ] = Join[ Most @ $nbtDefinitionCells, { { "d12", note }, { "d13", nbtHeader[ "Links", "Subsection" ] } } ];
            {
                nbt[ "ReadCells", <| "cells" -> "c12, Links" |> ],
                nbtWriteCells[ "<cell id='Links'>\n[Knots](https://example.com/knots)\n</cell>" ],
                Last @ nbtContent[ ]
            }
        ]
    ],
    {
        _? (StringContainsQ[ "See also [Knots](https://example.com/knots)" ]),
        "Wrote to abcdef11: changed Links.\n\nLinks is now: [Knots](https://example.com/knots)",
        TextData @ { ButtonBox[ "Knots", ___ ] } | TextData @ ButtonBox[ "Knots", ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-LinkOfAnotherCell"
]

(* In a definition notebook of another type, which has no blocks, text can't replace a cell of checkboxes, also if it is not
   locked (as in the template of an example). One that is locked can't be deleted. *)
VerificationTest[
    nbtWithDefinition[
        $nbtType = "Data";
        $nbtSources[ $nbtSource ] = Append[ $nbtDefinitionCells, { "d13", DeleteCases[ nbtCheckboxes[ False, True ], Editable -> _ ] } ];
        {
            nbt[ "ReadCells", <| "cells" -> "all" |> ];
            nbtEditCell[ "c13", "[ ]" -> "[x]" ],
            nbtWriteCells[ "<cell id='c13'>\n[x] Images\n</cell>" ],
            nbtWriteCells[ "<cell id='c7' delete='true'/>" ],
            $nbtWrites
        }
    ],
    { _? (StringContainsQ[ "is a generated cell" ]), _? (StringContainsQ[ "is a generated cell" ]), _? (StringStartsQ[ "Locked in abcdef11" ]), { } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-OtherNotebook"
]

(* The whole list of a section replaces lines, so the model has to have seen them. A section stays in its place. *)
VerificationTest[
    nbtWithDefinition @ {
        nbtWriteCells[ "<cell id='RelatedSymbols'>\nRange\n</cell>" ],
        nbtWriteCells[ "<cell id='RelatedSymbols' after='c3'/>" ],
        nbtWriteCells[ "<cell id='Title' delete='true'/>" ],
        nbt[ "ReadCells", <| "cells" -> "c2" |> ];
        nbtWriteCells[ "<cell id='c2'>\nHow to use it\n</cell>" ],
        $nbtWrites
    },
    {
        _? (StringContainsQ[ "RelatedSymbols has not been shown in this chat" ]),
        _? (StringContainsQ[ "RelatedSymbols is a section of the notebook, which stays in its place" ]),
        _? (StringContainsQ[ "Title is a section of the notebook that can't be left out" ]),
        _? (StringStartsQ[ "Locked in abcdef11" ]),
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Structured-Refused"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Evaluation*)

(* evaluate: true evaluates the Input and Code cells that the call wrote, and only those, each as one input cell. The
   generated cells right after such a cell are replaced by the cells of the evaluation: its Output cells and its
   Print, Message and Echo cells. The result shows the new cells. *)
VerificationTest[
    nbtWithFE @ nbtEvaluator[
        <|
            "f[x] + 1\ny = 5;\ny" -> nbtCellsResult[
                Cell[ BoxData @ RowBox @ { StyleBox[ RowBox @ { "f", "::", "argx" }, "MessageName" ], ": ", "\"bad\"" }, "Message", "MSG" ],
                nbtOutput @ RowBox @ { "1", "+", RowBox @ { "f", "[", "x", "]" } },
                nbtOutput[ "5" ]
            ]
        |>,
        {
            nbt[ "ReadCells" ];
            nbtWriteCells[ "<cell id='c1'>\nA title\n</cell>\n<cell style='Text'>\nText\n</cell>\n<cell id='c3'>\nf[x] + 1\ny = 5;\ny\n</cell>", "evaluate" -> True ],
            $nbtEvaluated,
            nbtStyles[ ],
            nbtCells[ ][[ { 5, 6, 7 }, 1 ]]
        }
    ],
    {
        "Wrote to abcdef11: changed c1, c3; new c7 (Text) after c1.\n\nEvaluated c3. Its output:\n<cell id='c8' style='Message, MSG' CellLabel='During evaluation of In[1]:='>\nf::argx: \"bad\"\n</cell>\n\n<cell id='c9' style='Output, EvaluationUnmatched'>\n1 + f[x]\n</cell>\n\n<cell id='c10' style='Output, EvaluationUnmatched'>\n5\n</cell>",
        { "f[x] + 1\ny = 5;\ny" },
        { { "Title" }, { "Text" }, { "Text" }, { "Input" }, { "Message", "MSG" }, { "Output", "EvaluationUnmatched" }, { "Output", "EvaluationUnmatched" }, { "Section" }, { "Input" } },
        {
            BoxData @ RowBox @ { StyleBox[ RowBox @ { "f", "::", "argx" }, "MessageName" ], ": ", "\"bad\"" },
            BoxData @ RowBox @ { "1", "+", RowBox @ { "f", "[", "x", "]" } },
            BoxData[ "5" ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-GH#1900"
]

(* A cell is evaluated without being changed by naming it: the result then does not say that nothing was changed. A
   cell that gives nothing loses its outputs. EditInCell evaluates the cell that it edits. *)
VerificationTest[
    nbtWithFE @ nbtEvaluator[
        <| "g[x]" -> nbtCellsResult @ nbtOutput[ "7" ] |>,
        {
            nbtWriteCells[ "<cell id='c3'/>", "evaluate" -> True ],
            $nbtWrites,
            nbtStyles[ ],
            nbtWriteCells[ "<cell id='c5'/>", "evaluate" -> True ],
            nbtEditCell[ "c6", "f" -> "g", "evaluate" -> True ]
        }
    ],
    {
        "Evaluated c3: it gives no output.",
        { { { "Delete", { "u4" } } } },
        { { "Title" }, { "Text" }, { "Input" }, { "Section" }, { "Input" } },
        $nbtNothing <> "\n\nNothing was evaluated: the call wrote no Input or Code cell.",
        "Edited c6 of abcdef11. It now reads:\n<cell id='c6' style='Input'>\ng[x]\n</cell>\n\nEvaluated c6. Its output:\n<cell id='c7' style='Output, EvaluationUnmatched'>\n7\n</cell>"
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Unchanged"
]

(* An evaluation that was stopped (it ran out of time) leaves the outputs of its cell as they were. So does an output
   that is locked in the notebook: the cell is then not evaluated at all. *)
VerificationTest[
    nbtWithFE @ nbtEvaluator[
        <|
            "1\nPause[100]\n2" -> Failure[ "CellSyntax", <|
                "MessageTemplate"   -> "`1` was stopped: `2`. What the evaluator gave: `3`",
                "MessageParameters" -> { "The code", "it did not finish within the time limit of the evaluator", "Out= 1" }
            |> ]
        |>,
        {
            nbtEditCell[ "c3", $nbtBody3 -> "1\nPause[100]\n2", "evaluate" -> True ],
            $nbtEvaluated,
            nbtStyles[ ],
            $nbtNotebooks[[ Key @ NotebookObject[ "snapshot-1" ], 4, 2 ]] = Cell[ BoxData @ "42", "Output", Deletable -> False ];
            nbtWriteCells[ "<cell id='c3'/>", "evaluate" -> True ],
            Length @ $nbtEvaluated
        }
    ],
    {
        "Edited c3 of abcdef11. It now reads:\n<cell id='c3' style='Input' CellLabel='In[1]:='>\n1\nPause[100]\n2\n</cell>\n\nc3's outputs are as they were. Cell c3 was stopped: it did not finish within the time limit of the evaluator. What the evaluator gave: Out= 1",
        { "1\nPause[100]\n2" },
        { { "Title" }, { "Text" }, { "Input" }, { "Output" }, { "Section" }, { "Input" } },
        "c3 was not evaluated: an output of it is locked in the notebook (not deletable), so it can't be replaced.",
        1
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Failure"
]

(* What a statement gives is written whatever it is: a cell with an output whose code is edited to something that
   evaluates to itself gets that as its output, with the label of the old one. The evaluator is the user's session,
   so the statement runs in this kernel. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`$toolOptions   = <| "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> "Session" |> |>
        },
        {
            nbtEditCell[ "c3", $nbtBody3 -> "{1, 2, 3}", "evaluate" -> True ],
            nbtCells[ ][[ 4 ]]
        }
    ],
    {
        "Edited c3 of abcdef11. It now reads:\n<cell id='c3' style='Input' CellLabel='In[1]:='>\n{1, 2, 3}\n</cell>\n\nEvaluated c3. Its output:\n<cell id='c7' style='Output' CellLabel='Out[1]='>\n{1, 2, 3}\n</cell>",
        Cell[ BoxData @ RowBox @ { "{", RowBox @ { "1", ",", "2", ",", "3" }, "}" }, "Output", CellLabel -> "Out[1]=" ]
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-OwnResult"
]

(* With the user's session as the evaluator, the kernel only has the definitions that the user has evaluated. A cell
   is evaluated whatever it uses, and its result is looked at: if that still holds a symbol that a cell of the
   notebook assigns and the kernel has no value for, the outputs stay, and the result says once which symbols those
   are, which cells define them (the nearest one above the cell) and how to evaluate them first. Following that
   replaces the output. A name that the cell binds itself (a pattern variable, an iterator, a rule, a local) and
   that another cell assigns is not held by the result, and the cell is evaluated. A statement that comes back as it
   is (MatrixForm of the symbol) holds the symbol, so its outputs stay too. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ "nbtProj = {1, 0}", "Input" ] },
                { "u2", Cell[ BoxData @ "\"old\"", "Output" ] },
                { "u3", Cell[ "nbtProj.nbtProj + 1", "Input" ] },
                { "u4", Cell[ BoxData @ "2", "Output" ] },
                { "u5", Cell[ "nbtF[nbtProj_] := 2 nbtProj\n{nbtF[2], Table[nbtProj^2, {nbtProj, 3}], 1 + 2 nbtProj /. nbtProj -> 3, Module[{nbtProj = 2}, nbtProj + 1]}", "Input" ] },
                { "u6", Cell[ BoxData @ "\"old\"", "Output" ] },
                { "u7", Cell[ "nbtProj = {0, 1};", "Input" ] },
                { "u8", Cell[ "MatrixForm[nbtProj]", "Input" ] },
                { "u9", Cell[ BoxData @ "\"old\"", "Output" ] }
            } |>,
            Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`$toolOptions   = <| "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> "Session" |> |>
        },
        WithCleanup[
            {
                nbtEditCell[ "c3", "+ 1" -> "+ 2", "evaluate" -> True ],
                nbtCells[ ][[ 4 ]],
                nbtWriteCells[ "<cell id='c5'/><cell id='c8'/>", "evaluate" -> True ],
                nbtCells[ ][[ { 6, 9 } ]],
                nbtWriteCells[ "<cell id='c1'/><cell id='c3'/>", "evaluate" -> True ],
                nbtCells[ ][[ { 2, 4 } ]]
            },
            Quiet @ Remove[ "*`nbtProj", "*`nbtF" ]
        ]
    ],
    {
        "Edited c3 of abcdef11. It now reads:\n<cell id='c3' style='Input'>\nnbtProj.nbtProj + 2\n</cell>\n\nc3 was evaluated, but its outputs are as they were. Its result still has symbols that the kernel has no value for: nbtProj (c1 defines it). To evaluate those cells first, name them with this one in one call: <cell id='c1'/><cell id='c3'/>. Cells are evaluated in the order of the notebook, whatever the order of the tags is: a defining cell that is below this one only counts for the next call.",
        Cell[ BoxData @ "2", "Output" ],
        "Evaluated c5. Its output:\n<cell id='c10' style='Output'>\n{4, {1, 4, 9}, 7, 3}\n</cell>\n\nc8 was evaluated, but its outputs are as they were. Its result still has symbols that the kernel has no value for: nbtProj (c7 defines it). To evaluate those cells first, name them with this one in one call: <cell id='c7'/><cell id='c8'/>. Cells are evaluated in the order of the notebook, whatever the order of the tags is: a defining cell that is below this one only counts for the next call.",
        { Cell[ BoxData @ RowBox @ { "{", RowBox @ { "4", ",", _RowBox, ",", "7", ",", "3" }, "}" }, "Output" ], Cell[ BoxData @ "\"old\"", "Output" ] },
        "Evaluated c1. Its output:\n<cell id='c11' style='Output'>\n{1, 0}\n</cell>\n\nEvaluated c3. Its output:\n<cell id='c12' style='Output'>\n3\n</cell>",
        { Cell[ BoxData @ RowBox @ { "{", RowBox @ { "1", ",", "0" }, "}" }, "Output" ], Cell[ BoxData @ "3", "Output" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Definitions"
]

(* A sandboxed evaluator never has the definitions of the notebook: what it gives is written, also with a symbol that
   a cell of the notebook assigns. Without the evaluator tool the edit is made, and the result says what evaluate
   needs. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ "nbtProj = {1, 0}", "Input" ] },
                { "u2", Cell[ "nbtProj.nbtProj + 1", "Input" ] },
                { "u3", Cell[ BoxData @ "2", "Output" ] }
            } |>
        },
        {
            nbtEvaluator[
                <| "nbtProj.nbtProj + 2" -> nbtCellsResult @ nbtOutput @ RowBox @ { "2", "+", RowBox @ { "nbtProj", ".", "nbtProj" } } |>,
                nbtEditCell[ "c2", "+ 1" -> "+ 2", "evaluate" -> True ]
            ],
            Block[ { Wolfram`Chatbook`Common`$selectedTools = <| |> }, nbtEditCell[ "c2", "+ 2" -> "+ 3", "evaluate" -> True ] ],
            nbtCells[ ][[ 2, 1 ]]
        }
    ],
    {
        "Edited c2 of abcdef11. It now reads:\n<cell id='c2' style='Input'>\nnbtProj.nbtProj + 2\n</cell>\n\nEvaluated c2. Its output:\n<cell id='c4' style='Output, EvaluationUnmatched'>\n2 + nbtProj.nbtProj\n</cell>",
        "Edited c2 of abcdef11. It now reads:\n<cell id='c2' style='Input'>\nnbtProj.nbtProj + 3\n</cell>\n\nNothing was evaluated: evaluate needs the Wolfram Language evaluator tool, which this chat does not have.",
        "nbtProj.nbtProj + 3"
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Sandboxed"
]

(* An output that an evaluation replaces keeps the label of the output that it replaces if the cell has as many
   outputs as before (Print and Message cells do not count). Other new outputs have no label. A new Print or Message
   cell is labeled after the label of the input, as the front end labels it. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ "a\nb", "Input", CellLabel -> "In[12]:=" ] },
                { "u2", Cell[ BoxData @ "1", "Output", CellLabel -> "Out[12]//MatrixForm=" ] },
                { "u3", Cell[ "printed", "Print" ] },
                { "u4", Cell[ BoxData @ "2", "Output", CellLabel -> "Out[13]=" ] }
            } |>
        },
        {
            nbtEvaluator[
                <| "a\nb" -> nbtCellsResult[ nbtOutput[ "10" ], Cell[ BoxData @ "\"p\"", "Print" ], nbtOutput[ "20" ] ] |>,
                nbtWriteCells[ "<cell id='c1'/>", "evaluate" -> True ]
            ],
            nbtCells[ ],
            nbtEvaluator[ <| "a\nb" -> nbtCellsResult @ nbtOutput[ "10" ] |>, nbtWriteCells[ "<cell id='c1'/>", "evaluate" -> True ] ],
            Rest @ nbtCells[ ]
        }
    ],
    {
        "Evaluated c1. Its output:\n<cell id='c5' style='Output, EvaluationUnmatched' CellLabel='Out[12]//MatrixForm='>\n10\n</cell>\n\n<cell id='c6' style='Print' CellLabel='During evaluation of In[12]:='>\n\"p\"\n</cell>\n\n<cell id='c7' style='Output, EvaluationUnmatched' CellLabel='Out[13]='>\n20\n</cell>",
        {
            Cell[ "a\nb", "Input", CellLabel -> "In[12]:=" ],
            Cell[ BoxData @ "10", "Output", "EvaluationUnmatched", CellLabel -> "Out[12]//MatrixForm=" ],
            Cell[ BoxData @ "\"p\"", "Print", CellLabel -> "During evaluation of In[12]:=" ],
            Cell[ BoxData @ "20", "Output", "EvaluationUnmatched", CellLabel -> "Out[13]=" ]
        },
        "Evaluated c1. Its output:\n<cell id='c8' style='Output, EvaluationUnmatched'>\n10\n</cell>",
        { Cell[ BoxData @ "10", "Output", "EvaluationUnmatched" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Labels"
]

(* The cells of a sandboxed evaluator that are not plain data are left out (see evaluateToCells), and the result says
   which. Echo cells (also EchoTiming, EchoBefore and EchoAfter) are generated cells, which an evaluation replaces. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ "EchoTiming[1]; EchoEvaluation[2]", "Input" ] },
                { "u2", Cell[ BoxData @ "0.1", "EchoTiming" ] },
                { "u3", Cell[ BoxData @ "2", "EchoBefore" ] },
                { "u4", Cell[ BoxData @ "2", "EchoAfter" ] }
            } |>
        },
        {
            nbtEvaluator[
                <| "EchoTiming[1]; EchoEvaluation[2]" -> <| "Cells" -> { Cell[ BoxData @ "0.2", "EchoTiming" ] }, "Left" -> { "EchoBefore", "EchoAfter" } |> |>,
                nbtWriteCells[ "<cell id='c1'/>", "evaluate" -> True ]
            ],
            Rest @ nbtCells[ ]
        }
    ],
    {
        "Evaluated c1. Its output:\n<cell id='c5' style='EchoTiming'>\n0.2\n</cell>\n2 cells that it made were left out (EchoBefore, EchoAfter): the evaluator runs in a sandbox, and only cells that are plain data are written.",
        { Cell[ BoxData @ "0.2", "EchoTiming" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-LeftOut-GH#1945"
]

(* A box in the code reaches the evaluator as an expression URI of the box, which the evaluator reads as the
   expression that the box stands for *)
VerificationTest[
    nbtWithFE @ nbtEvaluator[
        <| |>,
        nbt[ "WriteCells", <| "cells" -> "<cell id='c3'/>", "evaluate" -> True |> ];
        Replace[
            DeleteDuplicates @ StringCases[ First @ $nbtEvaluated, "![boxes](" ~~ uri: Except[ ")" ].. ~~ ")" :> uri ],
            { uri_String } :> {
                First @ $nbtEvaluated === "H = ![boxes](" <> uri <> ") - g",
                Wolfram`Chatbook`GetExpressionURI[ uri, HoldComplete ]
            }
        ]
    ],
    { True, HoldComplete[ RawBoxes[ FractionBox[ SuperscriptBox[ "p", "2" ], RowBox @ { "2", " ", "m" } ] ] ] },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Boxes"
]

(* With the evaluator tool, the statements run in its kernel, one after another (the last one leaves nothing of the
   test in the kernel). The evaluator is the user's session here, as in the AI Assistant, so the cells are written as
   the evaluation makes them: a Print cell and a plain Output cell. A statement that comes back as it is (its function
   is not defined, and no cell of the notebook assigns it) is the output of its cell. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`$toolOptions   = <| "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> "Session" |> |>
        },
        {
            nbtWriteCells[ "<cell style='Input'>\nnbtValue = 20 + 1;\nPrint[\"twice\"]; 2 nbtValue\nClear[nbtValue]\n</cell>", "evaluate" -> True ],
            Last @ nbtCells[ ],
            nbtEditCell[ "c6", "f[x]" -> "nbtNotDefined[3, x]", "evaluate" -> True ]
        }
    ],
    {
        "Wrote to abcdef11: new c7 (Input) at the end.\n\nEvaluated c7. Its output:\n<cell id='c8' style='Print'>\n\"twice\"\n</cell>\n\n<cell id='c9' style='Output'>\n42\n</cell>",
        Cell[ BoxData[ "42" ], "Output" ],
        "Edited c6 of abcdef11. It now reads:\n<cell id='c6' style='Input'>\nnbtNotDefined[3, x]\n</cell>\n\nEvaluated c6. Its output:\n<cell id='c10' style='Output'>\nnbtNotDefined[3, x]\n</cell>"
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-Evaluator"
]

(* The result shows the new cells as far as they fit into one result ($readBudget), and says how to read the others
   (a loop that prints would otherwise give a result of any size): *)
VerificationTest[
    nbtWithFE @ nbtEvaluator[
        <| "Do[Print[i], 100]" -> nbtCellsResult @@ ConstantArray[ Cell[ BoxData[ "\"" <> StringRepeat[ "a", 9000 ] <> "\"" ], "Print" ], 100 ] |>,
        nbtEditCell[ "c3", $nbtBody3 -> "Do[Print[i], 100]", "evaluate" -> True ]
    ],
    _String? (StringLength @ # < 41000 && StringEndsQ[
        #,
        "[Not shown: c" ~~ DigitCharacter.. ~~ " and the " ~~ DigitCharacter.. ~~ " cells after it. Read them with ReadCells, cells \"c" ~~ DigitCharacter.. ~~ "-c106\".]"
    ] &),
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-ResultBudget-GH#1900"
]

(* The check of the result only looks at the boxes of its Output cells (not at their styles), so a result without
   symbols doesn't read the notebook. When the check keeps the outputs, the result shows the other cells that the
   evaluation made, which are not written. *)
VerificationTest[
    nbtWithFE @ Block[
        {
            $nbtSources = <| $nbtSource -> {
                { "u1", Cell[ "nbtProj = {1, 0}", "Input" ] },
                { "u2", Cell[ "Print[\"seen\"]; nbtProj + 1", "Input" ] },
                { "u3", Cell[ BoxData @ "\"old\"", "Output" ] }
            } |>,
            Wolfram`Chatbook`Common`$selectedTools = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`$toolOptions   = <| "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> "Session" |> |>,
            $nbtNames = { }
        },
        WithCleanup[
            {
                Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`NotebookTools`Private`undefinedSymbols },
                    PrependTo[
                        DownValues @ Wolfram`Chatbook`Tools`NotebookTools`Private`undefinedSymbols,
                        HoldPattern[ Wolfram`Chatbook`Tools`NotebookTools`Private`undefinedSymbols[ _, _, names_ ] ] /;
                            (AppendTo[ $nbtNames, names ]; False) :> Null
                    ];
                    nbtEditCell[ "c2", "nbtProj + 1" -> "1 + 1", "evaluate" -> True ]
                ],
                $nbtNames,
                nbtEditCell[ "c2", "1 + 1" -> "nbtProj + 1", "evaluate" -> True ]
            },
            Quiet @ Remove[ "*`nbtProj" ]
        ]
    ],
    {
        _String? (StringEndsQ[ "<cell id='c5' style='Output'>\n2\n</cell>" ]),
        { { "2" } },
        _String? (StringEndsQ[ "but its outputs are as they were." ~~ __ ~~ "\nIt made these cells, which are not written:\n<cell style='Print'>\n\"seen\"\n</cell>" ])
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-Evaluate-NotWritten"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*evaluateToCells*)

(* The cells of the user's session are written as the evaluation makes them. *)
nbtEvaluatorTool // Attributes = { HoldRest };
nbtEvaluatorTool[ method_String, eval_ ] := Block[
    {
        Wolfram`Chatbook`Common`$toolOptions = <| "WolframLanguageEvaluator" -> <| $DefaultToolOptions[ "WolframLanguageEvaluator" ], "Method" -> method, "EvaluationTimeConstraint" -> 2 |> |>
    },
    eval
];

VerificationTest[
    nbtEvaluatorTool[ "Session", Wolfram`Chatbook`Common`evaluateToCells[ "Print[1, 2]; 1/0" ] ],
    <|
        "Cells" -> {
            Cell[ BoxData @ InterpretationBox[ RowBox @ { "1", "\[InvisibleSpace]", "2" }, SequenceForm[ 1, 2 ], Editable -> False ], "Print" ],
            Cell[ BoxData @ TemplateBox[ { "Power", "infy", _String, ___ }, "MessageTemplate", ___ ], "Message" ],
            Cell[ BoxData[ "ComplexInfinity" ], "Output" ]
        },
        "Left" -> { }
    |>,
    { Power::infy },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EvaluateToCells-Session"
]

(* An empty cell gives no cells (the evaluator refuses empty code): *)
VerificationTest[
    nbtEvaluatorTool[ "Session", Wolfram`Chatbook`Common`evaluateToCells[ " \n" ] ],
    <| "Cells" -> { }, "Left" -> { } |>,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EvaluateToCells-Empty"
]

VerificationTest[
    nbtEvaluatorTool[ "Session", Wolfram`Chatbook`Common`evaluateToCells[ "1\nPause[10]" ] ],
    Failure[ "CellSyntax", KeyValuePattern[ "MessageParameters" -> { _, "it did not finish within the time limit of the evaluator", _String? (StringContainsQ[ "1" ]) } ] ],
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EvaluateToCells-Stopped"
]

(* A sandboxed evaluator makes its Message cells as text and its Print cells without the interpretation of
   SequenceForm, so that they are plain data. Other cells that are not are left out, and an Output cell that is not
   refuses the cell. These tests launch a sandbox kernel, which isn't possible in every test environment. *)
VerificationTest[
    $nbtLocalEvaluator = MatchQ[ Quiet @ WolframLanguageToolEvaluate[ "1 + 1", "Result", Method -> "Local" ], HoldCompleteForm[ 2 ] ],
    True|False,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-EvaluateToCells-LocalAvailable"
]

If[ $nbtLocalEvaluator,
    VerificationTest[
        nbtEvaluatorTool[ "Local", Wolfram`Chatbook`Common`evaluateToCells[ "Print[1, 2]; 1/0" ] ],
        <|
            "Cells" -> {
                Cell[ BoxData @ RowBox @ { "1", "\[InvisibleSpace]", "2" }, "Print" ],
                Cell[
                    BoxData @ RowBox @ {
                        StyleBox[ RowBox @ { "Power", "::", "infy" }, "MessageName" ],
                        ": ",
                        "\"Infinite expression 1/0 encountered.\""
                    },
                    "Message",
                    "MSG"
                ],
                Cell[ BoxData[ "ComplexInfinity" ], "Output" ]
            },
            "Left" -> { }
        |>,
        SameTest -> MatchQ,
        TestID   -> "NotebookTools-EvaluateToCells-Local"
    ]
]

If[ $nbtLocalEvaluator,
    VerificationTest[
        nbtEvaluatorTool[ "Local", Wolfram`Chatbook`Common`evaluateToCells[ "EchoEvaluation[1 + 1];" ] ],
        <| "Cells" -> { }, "Left" -> { "EchoBefore", "EchoAfter" } |>,
        SameTest -> MatchQ,
        TestID   -> "NotebookTools-EvaluateToCells-Local-LeftOut"
    ]
]

If[ $nbtLocalEvaluator,
    VerificationTest[
        nbtEvaluatorTool[ "Local", Wolfram`Chatbook`Common`evaluateToCells[ "Print[2]; Graphics[Disk[]]" ] ],
        Failure[ "CellSyntax", KeyValuePattern[ "MessageTemplate" -> _String? (StringContainsQ[ "the boxes of an output are not written" ]) ] ],
        SameTest -> MatchQ,
        TestID   -> "NotebookTools-EvaluateToCells-Local-Output"
    ]
]

(* Echo of a graphic and EchoEvaluation don't leave the sandbox kernel typesetting later graphics as text (GH#1969).
   The kernel computes BoxForm`oldfe from $Notebooks the first time it typesets a graphic or control, and then keeps
   it. A sandbox kernel that has already typeset one (for example, at startup when Chatbook is loaded from source) has
   it as False, which hides the bug, so each evaluation gives it a definition like the kernel's, computed on first
   use: *)
If[ $nbtLocalEvaluator,
    VerificationTest[
        nbtEvaluatorTool[
            "Local",
            Wolfram`Chatbook`Common`evaluateToCells /@ {
                "Block[{BoxForm`oldfe},
                    BoxForm`oldfe := (BoxForm`oldfe = TrueQ[$Notebooks]);
                    Echo[Graphics[Disk[]]];
                    Head @ ToBoxes @ Graphics @ Disk[]
                ]",
                "Block[{BoxForm`oldfe},
                    BoxForm`oldfe := (BoxForm`oldfe = TrueQ[$Notebooks]);
                    EchoEvaluation[1 + 1];
                    Head @ ToBoxes @ Graphics @ Disk[]
                ]"
            }
        ],
        {
            <| "Cells" -> { Cell[ BoxData[ "GraphicsBox" ], "Output" ] }, "Left" -> { "Echo" } |>,
            <| "Cells" -> { Cell[ BoxData[ "GraphicsBox" ], "Output" ] }, "Left" -> { "EchoBefore", "EchoAfter" } |>
        },
        SameTest -> MatchQ,
        TestID   -> "NotebookTools-EvaluateToCells-Local-Echo-GH#1969"
    ]
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Showing the Edits*)

(* The user is shown the edits of a snapshot of an open notebook in the notebook, given the ExpressionUUIDs of the
   edited cells, and the snapshot is closed. If they can't be shown, a message says so, and the snapshot is closed all
   the same, which discards them: it would stand for the notebook under its id, and its show would fail again after
   every later call. (The tools here are called outside of a chat's tool calls, so the edits are shown when nbtShow
   ends the turn.) *)
VerificationTest[
    nbtWithFE[
        {
            nbtEditCell[ "c1", "Mechanics" -> "Dynamics" ];
            Block[ { $nbtDiffResult = Failure[ "NoUUIDs", <| "MessageTemplate" -> "a cell has no ExpressionUUID, or two have the same." |> ] },
                nbtShow[ ]
            ],
            $nbtClosed,
            nbtEditCell[ "c1", "Mechanics" -> "Dynamics" ];
            nbtWriteCells @ $nbtNew;
            nbtShow[ ],
            $nbtShown,
            $nbtClosed
        }
    ],
    {
        { },
        { NotebookObject[ "snapshot-1" ] },
        { },
        { { $nbtSource, NotebookObject[ "snapshot-1" ], { "u1" } }, { $nbtSource, NotebookObject[ "snapshot-2" ], { "u1" } } },
        { NotebookObject[ "snapshot-1" ], NotebookObject[ "snapshot-2" ] }
    },
    { Chatbook::ShowEditsFailed },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits"
]

(* The end of a turn shows the edits of that chat's snapshots only, and leaves a snapshot without edits open (one of
   a new notebook or of a file, which later turns read). A new cell is no edited cell: the comparison finds it, since
   only the snapshot has it. *)
VerificationTest[
    nbtWithFE @ {
        nbtChat[ "chat-1", nbtWriteCells @ $nbtNew; nbt[ "OpenNotebook" ] ];
        nbtChat[ "chat-2", nbtShow[ ] ],
        $nbtShown,
        nbtChat[ "chat-1", nbtShow[ ] ],
        $nbtShown
    },
    {
        { "abcdef11", "s1" },
        { },
        { "s1" },
        { { $nbtSource, NotebookObject[ "snapshot-1" ], { } } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-ChatSnapshots"
]

(* A notebook that the user excluded from chats after the snapshot was made is not shown the edits: nothing is
   written to it, and the snapshot is closed, which discards them *)
VerificationTest[
    nbtWithFE[
        nbtEditCell[ "c1", "Mechanics" -> "Dynamics" ];
        { Block[ { $nbtExcluded = True }, nbtShow[ ] ], $nbtShown, $nbtClosed }
    ],
    { { }, { }, { NotebookObject[ "snapshot-1" ] } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-ExcludedSince"
]

(* A notebook that the user closed before the turn ended can't be shown the edits either: the snapshot is closed,
   with no message, rather than kept for later turns, whose tool calls would read and edit it. This holds also if the
   front end still gives cells for the closed notebook, those of an open copy of its file (GH#1968). *)
VerificationTest[
    nbtWithFE[
        nbtEditCell[ "c1", "Mechanics" -> "Dynamics" ];
        { Block[ { $nbtClosedSource = $nbtSource }, nbtShow[ ] ], $nbtShown, $nbtClosed }
    ],
    { { }, { }, { NotebookObject[ "snapshot-1" ] } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-ClosedSince"
]

(* Nor can a file that was deleted, moved or renamed before the turn ended. Its comparison would fail at every later
   turn too: in the front end CellDiff gives InvalidSnapshot, and the comparison against a Notebook expression then
   gives the InvalidSource that the made-up one gives at once. A message says so once, nothing is compared, and the
   snapshot is closed, which discards the edits, so that a later call without notebook reads the user's notebook rather
   than the snapshot (GH#1911). *)
VerificationTest[
    nbtWithFE @ Module[ { file },
        file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            $nbtSources[ ExpandFileName @ file ] = $nbtSourceCells;
            {
                StringStartsQ[ nbtEditCell[ "c1", "Mechanics" -> "Dynamics", "notebook" -> file ], "Edited c1 of s1." ],
                DeleteFile @ file;
                Block[
                    {
                        $nbtDiffResult = Failure[
                            "InvalidSource",
                            <| "MessageTemplate" -> "`1` is not an open notebook or a notebook file.", "MessageParameters" -> { file } |>
                        ]
                    },
                    { nbtShow[ ], nbtShow[ ] }
                ],
                $nbtShown,
                $nbtClosed,
                nbt[ "ReadCells", <| "cells" -> "c1" |> ]
            },
            If[ FileExistsQ @ file, DeleteFile @ file ]
        ]
    ],
    {
        True,
        { { }, { } },
        { },
        { NotebookObject[ "snapshot-1" ] },
        "<cell id='c1' style='Title'>\nHamiltonian Mechanics\n</cell>"
    },
    { Chatbook::ShowEditsFailed },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-FileGone-GH#1911"
]

(* If the changed cells of a file alone do not do (CellDiff then asks for the whole snapshot, which NotebookGet does not
   give right), the file is compared against a Notebook expression that the tools make: the cells of the snapshot in
   their order, each with its ExpressionUUID *)
VerificationTest[
    nbtWithFE @ Module[ { file },
        file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            $nbtSources[ ExpandFileName @ file ] = $nbtSourceCells;
            nbtEditCell[ "c1", "Mechanics" -> "Dynamics", "notebook" -> file ];
            Block[ { $nbtDiffResult = Failure[ "InvalidSnapshot", <| |> ] }, { nbtShow[ ], Length @ $nbtShown, Last @ Last @ $nbtShown } ],
            DeleteFile @ file
        ]
    ],
    {
        { },
        2,
        Notebook @ {
            Cell[ "Hamiltonian Dynamics", "Title", ExpressionUUID -> "u1" ],
            Cell[ TextData @ { "The ", $nbtBold, " pendulum, see ", $nbtLink, "." }, "Text", CellTags -> "intro", ExpressionUUID -> "u2" ],
            Cell[ BoxData @ $nbtCode, "Input", CellLabel -> "In[1]:=", ExpressionUUID -> "u3" ],
            Cell[ BoxData @ "42", "Output", CellLabel -> "Out[1]=", ExpressionUUID -> "u4" ],
            Cell[ "Equations of motion", "Section", ExpressionUUID -> "u5" ],
            Cell[ BoxData @ RowBox @ { "f", "[", "x", "]" }, "Input", ExpressionUUID -> "u6" ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-WholeFile"
]

(* A file that is still there when the turn ends is compared as before: its edits are shown, with no message, and the
   snapshot is closed. This one (and -ShowEdits-WholeFile) fails if the check of -ShowEdits-FileGone-GH#1911 takes a
   file that exists for gone. *)
VerificationTest[
    nbtWithFE @ Module[ { file },
        file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
        WithCleanup[
            Put[ Notebook[ { } ], file ];
            $nbtSources[ ExpandFileName @ file ] = $nbtSourceCells;
            nbtEditCell[ "c1", "Mechanics" -> "Dynamics", "notebook" -> file ];
            { nbtShow[ ], $nbtShown === { { ExpandFileName @ file, NotebookObject[ "snapshot-1" ], { "u1" } } }, $nbtClosed },
            DeleteFile @ file
        ]
    ],
    { { }, True, { NotebookObject[ "snapshot-1" ] } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-File"
]

(* A chat shows the edits of a tool call right after the call, once its next request is sent (so that this takes place
   while the model answers), with no tool call for it, and finishes what it showed when the turn ends: here a headless
   chat (AgentEvaluate, with the service replaced by a script) in which the model writes a cell and then replies. The
   tool is a stand-in for WriteCells, which this front end and a headless chat do not enable. The show after the call
   is a stand-in that records when it is called (FrontEnd-PerCall tests the show itself), so the end of the turn shows
   the snapshot. *)
VerificationTest[
    nbtWithFE @ Module[ { calls = 0, chunks, submit, result, shows = { } },
        chunks = {
            {
                <| "BodyChunkProcessed" -> { <|
                    "ResponseID"        -> "resp",
                    "ToolRequestsChunk" -> { LLMToolRequest[ "add_cells", { "cells" -> $nbtNew }, "RequestID" -> "call" ] }
                |> } |>,
                <| "BodyChunkProcessed" -> { <| "ResponseID" -> "resp", "FinishReason" -> "completed" |> } |>
            },
            { <| "BodyChunkProcessed" -> { <| "ResponseID" -> "resp", "ContentChunk" -> "Done", "Type" -> "Text" |> } |> }
        };
        submit[ messages_, config_, opts___ ] := Module[ { handlers },
            handlers = Lookup[ { opts }, HandlerFunctions ];
            calls++;
            Scan[ handlers[ "BodyChunkReceived" ], chunks[[ calls ]] ];
            handlers[ "TaskFinished" ][ <| "TaskStatus" -> "Finished", "EventName" -> "TaskFinished", "StatusCode" -> 200 |> ];
            None
        ];
        (* A tool that is given in the settings stays in the tool box for the session, so the tool box is restored: *)
        result = Block[
            {
                Wolfram`Chatbook`Common`$responsesAPIAvailable = True,
                Wolfram`Chatbook`Common`showToolCallEdits = AppendTo[ shows, { calls, Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots } ] &
            },
            Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
                Wolfram`Chatbook`AgentEvaluate[
                    "Add a cell",
                    <|
                        "Model"               -> <| "Service" -> "OpenAI", "Name" -> "gpt-5.2" |>,
                        "Authentication"      -> Automatic,
                        "LLMEvaluator"        -> "PlainChat",
                        "ToolsEnabled"        -> True,
                        "Tools"               -> { LLMTool[ { "add_cells", "Writes cells." }, { "cells" -> "String" }, nbt[ "WriteCells", # ] & ] },
                        "ProcessingFunctions" -> <| "ChatSubmit" -> submit |>
                    |>
                ]
            ]
        ];
        { calls, result, shows, $nbtShown, Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots, $nbtFinished }
    ],
    {
        2,
        _String? (StringEndsQ[ "Done" ]),
        { { 2, { "abcdef11" } } },
        { { $nbtSource, NotebookObject[ "snapshot-1" ], { } } },
        { },
        { { $nbtSource, None } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-AfterToolCall"
]

(* What a call did to a snapshot of an open notebook, from the ExpressionUUIDs of the cells: in the notebook now (x is
   a cell that the user added while the call ran, which is left alone), in the snapshot when it was made and now, and
   those of the cells that the call replaced. The moved cells are those outside of the longest run of cells that keep
   their order, and the moved and new cells go after the cell before them that stays in its place. *)
VerificationTest[
    Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[
        { "a", "b", "c", "d", "e", "x" },
        { "a", "b", "c", "d", "e" },
        { "a", "n1", "d", "b", "c", "n2" },
        { "b", "n1" }
    ],
    <|
        "Changed" -> { "b" },
        "Deleted" -> { "e" },
        "Moved"   -> { "d" },
        "New"     -> { "n1", "n2" },
        "Runs"    -> { { "a", "After", { "n1", "d" } }, { "c", "After", { "n2" } } }
    |>,
    TestID -> "NotebookTools-InPlaceSets"
]

(* Nine cells that are moved before one are shown as that one cell moved. A cell that the user resolved while the call
   ran (u4, which has another ExpressionUUID now) is left out, and moved cells before the first cell that stays go
   before it. *)
VerificationTest[
    With[ { u = Table[ "u" <> ToString @ i, { i, 12 } ] },
        Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[
            Prepend[ ReplacePart[ u, 4 -> "r4" ], "x" ],
            u,
            Join[ { "u12" }, u[[ { 1 } ]], u[[ 3 ;; 11 ]], u[[ { 2 } ]] ],
            { }
        ][[ { "Moved", "Deleted", "Runs" } ]]
    ],
    <| "Moved" -> { "u12", "u2" }, "Deleted" -> { }, "Runs" -> { { "u1", "Before", { "u12" } }, { "u11", "After", { "u2" } } } |>,
    TestID -> "NotebookTools-InPlaceSets-Moved"
]

(* A cell that only shows a deletion (d) is no cell of the model, which can't move it, so it is left alone. Here the
   model moved x and y after a, and a run of two ties with x, y: the tie would otherwise take a and d for moved, which
   shows the deletion again and an empty inserted cell for d. *)
VerificationTest[
    {
        Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[ { "x", "y", "a", "d", "e" }, { "x", "y", "a", "d", "e" }, { "a", "d", "x", "y", "e" }, { }, { "d" } ],
        Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[ { "x", "y", "a", "d", "e" }, { "x", "y", "a", "d", "e" }, { "a", "d", "x", "y", "e" }, { } ][ "Moved" ]
    },
    {
        <| "Changed" -> { }, "Deleted" -> { }, "Moved" -> { "a" }, "New" -> { }, "Runs" -> { { "x", "Before", { "a" } } } |>,
        { "a", "d" }
    },
    TestID -> "NotebookTools-InPlaceSets-Hidden"
]

(* The writes that show those sets with CellDiff's cells: a changed cell shows its change against the cell as it was,
   or against the original of a cell that shows a change already (and is written without a change if it reads as its
   original again); a deleted cell shows its deletion under its own ExpressionUUID; a moved cell is a deletion with a
   new ExpressionUUID at the old place and an insertion at the new one; a new cell is an insertion. *)
VerificationTest[
    Module[ { host, sets, plan },
        host = Cell[ "newer", "Text", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "orig", "Text" ] ] ];
        sets = Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[
            { "u1", "u2", "u3", "u4", "u5", "u6" },
            { "u1", "u2", "u3", "u4", "u5", "u6" },
            { "u5", "u1", "n1", "u2", "u3", "u6" },
            { "u2", "u3" }
        ];
        plan = Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceWrites[
            { "u1", "u2", "u3", "u4", "u5", "u6" },
            sets,
            <| "u2" -> Cell[ "old", "Text" ], "u3" -> host, "u4" -> Cell[ "gone", "Text" ], "u5" -> Cell[ "five", "Text" ] |>,
            <| "u2" -> Cell[ "new", "Text" ], "u3" -> Cell[ "orig", "Text", CellTags -> { "NotebookDiff" } ], "u5" -> Cell[ "five", "Text" ], "n1" -> Cell[ "n1", "Text" ] |>
        ];
        {
            Cases[ plan[ "Insert" ], { anchor_, side_, { Cell[ text_, ___, CellTags -> tags_, ExpressionUUID -> uuid_ ] } } :> { anchor, side, text, tags, uuid } ],
            Cases[ plan[ "Replace" ], { uuid_, { cell_ } } :> { uuid, First @ cell, Cases[ cell, (_ -> FE`CellDiffData[ _, old_ ]) :> old ], Lookup[ Options @ cell, ExpressionUUID ] } ],
            plan[ "Delete" ],
            plan[ "Order" ],
            plan[ "Written" ],
            Map[ { #[ "Kind" ], #[ "Of" ] } &, plan[ "Shown" ] ]
        }
    ],
    {
        {
            { "u1", "Before", "five", { "NotebookDiff", "NotebookDiffInserted" }, "u5" },
            { "u1", "After", "n1", { "NotebookDiff", "NotebookDiffInserted" }, "n1" }
        },
        {
            { "u2", "new", { Cell[ "old", "Text" ] }, "u2" },
            { "u3", "orig", { }, "u3" },
            { "u4", TextData[ "" ], { Cell[ "gone", "Text" ] }, "u4" },
            { "u5", TextData[ "" ], { Cell[ "five", "Text" ] }, Except[ "u5", _String ] }
        },
        { },
        { "u5", "u1", "n1", "u2", "u3", "u4", _String, "u6" },
        { "u2", "u3", "u4", "u5" },
        KeyValuePattern @ {
            "u2" -> { "Changed", "u2" }, "u4" -> { "Deleted", "u4" }, "u5" -> { "Inserted", "u5" }, "n1" -> { "Inserted", "n1" },
            _String -> { "Deleted", "u5" }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-InPlaceWrites"
]

(* A cell that shows an insertion has no original: a change of it stays an insertion, and its deletion deletes it *)
VerificationTest[
    Module[ { inserted, plan },
        inserted = Cell[ "added", "Text", CellTags -> { "NotebookDiff", "NotebookDiffInserted" }, CellDiff -> FE`CellDiffData[ 1, Cell[ TextData[ "" ], "Text" ] ] ];
        plan = Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceWrites[
            { "u1", "u2" },
            Wolfram`Chatbook`Tools`NotebookTools`Private`inPlaceSets[ { "u1", "u2" }, { "u1", "u2" }, { "u1" }, { "u1" } ],
            <| "u1" -> inserted, "u2" -> inserted |>,
            <| "u1" -> Cell[ "added more", "Text", CellTags -> { "NotebookDiff", "NotebookDiffInserted" } ] |>
        ];
        { plan[ "Replace" ][[ All, 2, 1, 1 ]], plan[ "Delete" ], plan[ "Order" ], plan[ "Shown" ][[ All, "Kind" ]] }
    ],
    { { "added more" }, { "u2" }, { "u1" }, <| "u1" -> "Inserted" |> },
    TestID -> "NotebookTools-InPlaceWrites-Inserted"
]

(* The edits of an open notebook are written with private functions of CellDiff (cellDiff), which a new copy of
   Assets/CellDiff must still define. The tests that use the toolbar's functions need a front end that makes
   snapshots, so this one checks them all where CI runs. host is an inert head, which pairedCells, insertedCell and
   deletedCell give and shownCell replaces. The functions that write over cells must make them deletable first, which the
   FE repository's copy did not do: NotebookTools-FrontEnd-NotDeletable* test that, but not where CI runs. *)
VerificationTest[
    Wolfram`Chatbook`Tools`NotebookTools`Private`notebookDiffFunction[ ];
    {
        Select[
            Join[
                "CellDiffNotebookDiff`Private`" <> # & /@ {
                    "pairedCells", "insertedCell", "deletedCell", "hostCell", "taggedCell", "stableCell", "withoutTags",
                    "$acceptedCell", "$rejectedCell", "restoreOptions", "diffToolbar", "diffOptions", "$attachToolbar",
                    "$toolbarInk"
                },
                "CellDiffControlStyles`" <> # & /@ { "CellDiffStyleDefinitions", "CellDiffToolbarButton", "CellDiffToolbarGroup" }
            ],
            ToExpression[ #, InputForm, Function[ symbol, OwnValues @ symbol === { } && DownValues @ symbol === { }, HoldFirst ] ] &
        ],
        Select[
            { "pairedCells", "insertedCell", "deletedCell" },
            FreeQ[ ToExpression[ "CellDiffNotebookDiff`Private`" <> #, InputForm, DownValues ], Symbol[ "CellDiffNotebookDiff`Private`host" ] ] &
        ],
        Select[
            { "Private`resolveButton", "Private`spanPackets", "ShowNotebookDiff" },
            FreeQ[
                ToExpression[ "CellDiffNotebookDiff`" <> #, InputForm, DownValues ],
                (Deletable -> True) | Symbol[ "CellDiffNotebookDiff`Private`unlockPacket" ]
            ] &
        ]
    },
    { { }, { }, { } },
    TestID -> "NotebookTools-CellDiffFunctions"
]

(* The toolbar that a notebook that shows changes gets at the end of the turn (finishShownDiff) has the approval menu
   after CellDiff's buttons, showing the scope that approves the edits. The toolbar that the notebook's dynamic
   expression attaches when it is opened again has no menu. If the notebook's edits are approved, its Accept All is
   pressed, which is evaluated when the turn has ended. This needs no snapshots, so it runs where CI runs.
   Each case has its own notebook: once a notebook has the dynamic expression, setting its tagging rules evaluates it
   again, which can attach the toolbar without the menu before the next finishShownDiff attaches its own. *)
VerificationTest[
    UsingFrontEnd @ WithoutGlobalChatSetting[ "AutoApplyNotebookEdits", Module[ { finish },
        finish = Function[ approve, Module[ { nb, options, pressed = { }, toolbars },
            WithCleanup[
                nb      = NotebookPut @ Notebook @ { Cell[ "Changed", "Text", CellTags -> { "NotebookDiff" } ] };
                options = Options[ nb, { StyleDefinitions, NotebookDynamicExpression } ];
                CurrentValue[ nb, { TaggingRules, "ChatNotebookSettings", "AutoApplyNotebookEdits" } ] = approve;
                Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`pressButton = AppendTo[ pressed, { ## } ] & },
                    Wolfram`Chatbook`Tools`NotebookTools`Private`finishShownDiff[ nb, options ]
                ];
                toolbars = Cells[ nb, AttachedCell -> True, CellTags -> "NotebookDiffToolbar" ];
                {
                    Length @ toolbars,
                    Cases[
                        NotebookRead @ toolbars,
                        ActionMenuBox[ _, items_List, ___ ] :> Cases[
                            items,
                            HoldPattern[ key_String :> CompoundExpression[ ___, _[ "AutoApplyNotebookEdits", _, choice_String ], ___ ] ] :> { ToExpression @ key, choice }
                        ],
                        Infinity
                    ],
                    Cases[ NotebookRead @ toolbars, DynamicModuleBox[ { Verbatim[ Set ][ _, start_String ] }, ___ ] :> start, Infinity ],
                    FreeQ[ Options[ nb, NotebookDynamicExpression ], ActionMenuBox ],
                    Cases[ NotebookRead @ toolbars, HoldPattern[ BoxID -> id_String ] :> id, Infinity ],
                    MatchQ[ pressed, { } | { { nb, _CellObject, "NotebookDiffAcceptAll" } } ] && NotebookRead @ pressed[[ All, 2 ]] === NotebookRead @ Take[ toolbars, Length @ pressed ],
                    Length @ pressed
                },
                NotebookClose @ nb
            ]
        ] ];
        { finish[ Inherited ], finish[ True ] }
    ] ],
    {
        { 1, { { { "Always ask", "Ask" }, { "Don't ask again", "Always" }, { "Don't ask again this session", "Session" }, { "Don't ask again for this notebook", "Notebook" } } }, { "Always ask" }, True, { "NotebookDiffAcceptAll", "NotebookDiffRejectAll" }, True, 0 },
        { 1, { { { "Always ask", "Ask" }, { "Don't ask again", "Always" }, { "Don't ask again this session", "Session" }, { "Don't ask again for this notebook", "Notebook" } } }, { "Don't ask again for this notebook" }, True, { "NotebookDiffAcceptAll", "NotebookDiffRejectAll" }, True, 1 }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ApprovalToolbar"
]

(* A new notebook has no source to compare with: it is shown as it is, as a Notebook expression of its cells *)
VerificationTest[
    nbtWithFE[
        nbt[ "OpenNotebook" ];
        { nbtWriteCells[ "<cell style='Title'>\nA title\n</cell>\n" <> $nbtNew ], nbtCells[ ], nbtShow[ ], $nbtShown }
    ],
    {
        "Wrote to s1: new c1 (Title), c2 (Text) at the end.",
        { Cell[ "A title", "Title" ], Cell[ "New text", "Text" ] },
        { },
        { { None, Notebook @ { Cell[ "A title", "Title", ExpressionUUID -> _String ], Cell[ "New text", "Text", ExpressionUUID -> _String ] } } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShowEdits-NewNotebook"
]

(* A notebook that shows changes that the chat's turn made can be edited. A cell that only shows a deletion is not
   the model's cell any more (its id says that an earlier call deleted it). What the user did with the changes since
   is in the next result for the notebook, once: here the user rejected the change of c5, whose cell has another
   ExpressionUUID now (u5x) and keeps its id. *)
VerificationTest[
    nbtWithFE @ Module[ { host, deleted },
        nbt[ "GetOutline" ];
        host    = Cell[ "Equations of rest", "Section", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Equations of motion", "Section" ] ] ];
        deleted = Cell[ TextData[ "" ], "Text", CellTags -> { "NotebookDiff", "NotebookDiffDeleted" }, CellDiff -> FE`CellDiffData[ 1, $nbtSourceCells[[ 2, 2 ]] ] ];
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, { 2 -> { "u2", deleted }, 5 -> { "u5x", Cell[ "Equations of motion", "Section" ] } } ];
        Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs = <|
            { None, $nbtSource } -> <|
                "Order" -> $nbtSourceCells[[ All, 1 ]],
                "Cells" -> <|
                    "u2" -> <| "Kind" -> "Deleted", "Cell" -> deleted, "Of" -> "u2" |>,
                    "u5" -> <| "Kind" -> "Changed", "Cell" -> host, "Of" -> "u5" |>
                |>
            |>
        |>;
        {
            nbt[ "GetOutline" ],
            nbt[ "ReadCells", <| "cells" -> "c5" |> ],
            nbtWriteCells[ "<cell id='c2' delete='true'/>" ],
            nbtEditCell[ "c5", "motion" -> "rest" ],
            $nbtCount
        }
    ],
    {
        _String? (StringStartsQ[ #, "Notebook abcdef11: The user rejected these changes that your calls made: the change of c5. Those cells are as they were before. Don't make these changes again unless the user asks for them.

abcdef11 (\"Hamiltonian Mechanics\"), 5 cells" ] && StringFreeQ[ #, "c2 " ] &),
        "<cell id='c5' style='Section'>
Equations of motion
</cell>",
        "c2 is not in abcdef11 any more: an earlier call of this chat deleted it, with its content. If the cell is still needed, write it as a new cell (<cell style='...'>...</cell>, with after= or before= for its place). To move a cell, do not delete it: <cell id='c7' before='c2'/> moves it as it is.",
        "Edited c5 of abcdef11. It now reads:
<cell id='c5' style='Section'>
Equations of rest
</cell>",
        2
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-ShownChanges"
]

(* What the user did with a cell that showed a change, from the cell in its place: the model's cell is an accept, the
   original a reject, anything else an edit. The front end's own controls leave an empty cell when the user rejects an
   insertion or accepts a deletion, and a gone cell counts the same. *)
VerificationTest[
    nbtWithFE @ Module[ { resolution, changed, inserted, deleted },
        resolution = Wolfram`Chatbook`Tools`NotebookTools`Private`resolution;
        changed    = <| "Kind" -> "Changed", "Cell" -> Cell[ "new", "Text", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "old", "Text" ] ] ] |>;
        inserted   = <| "Kind" -> "Inserted", "Cell" -> Cell[ "new", "Text", CellTags -> { "NotebookDiff", "NotebookDiffInserted" } ] |>;
        deleted    = <| "Kind" -> "Deleted", "Cell" -> Cell[ TextData[ "" ], "Text", CellTags -> { "NotebookDiff", "NotebookDiffDeleted" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "old", "Text" ] ] ] |>;
        {
            resolution[ changed, Cell[ "new", "Text" ] ],
            resolution[ changed, Cell[ "old", "Text" ] ],
            resolution[ changed, Cell[ "other", "Text" ] ],
            resolution[ changed, None ],
            resolution[ inserted, Cell[ "new", "Text" ] ],
            resolution[ inserted, Cell[ "", "Text" ] ],
            resolution[ inserted, None ],
            resolution[ deleted, Cell[ "old", "Text" ] ],
            resolution[ deleted, Cell[ TextData[ "" ], "Text" ] ],
            resolution[ deleted, None ]
        }
    ],
    { "Accepted", "Rejected", "Edited", "Deleted", "Accepted", "Rejected", "Rejected", "Rejected", "Accepted", "Accepted" },
    TestID -> "NotebookTools-ShownChanges-Resolution"
]

(* A cell that the user resolved some of the changes of (with the controls of each change) still shows a change, under
   another ExpressionUUID (u5x): it keeps its id, and it is followed, so that when the user rejects the rest (u5y), the
   next result says so. It is told as a change, since the cell keeps what the user accepted of it. *)
VerificationTest[
    nbtWithFE @ Module[ { host, key },
        nbt[ "GetOutline" ];
        host = Cell[ "Equations of rest", "Section", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Equations of motion", "Section" ] ] ];
        key  = { None, $nbtSource };
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, 5 -> { "u5x", host } ];
        Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs = <|
            key -> <| "Order" -> $nbtSourceCells[[ All, 1 ]], "Cells" -> <| "u5" -> <| "Kind" -> "Changed", "Cell" -> host, "Of" -> "u5" |> |> |>
        |>;
        {
            nbt[ "ReadCells", <| "cells" -> "c5" |> ],
            Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs[ key, "Cells" ],
            $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, 5 -> { "u5y", Cell[ "Equations of motion", "Section" ] } ];
            nbt[ "ReadCells", <| "cells" -> "c5" |> ],
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs[ key, "Cells" ]
        }
    ],
    {
        "<cell id='c5' style='Section'>
Equations of rest
</cell>",
        { "u5x" },
        "Notebook abcdef11: The user changed cells that showed your changes: c5. Read them again before you change them.

<cell id='c5' style='Section'>
Equations of motion
</cell>",
        <| |>
    },
    TestID -> "NotebookTools-ShownChanges-Followed"
]

(* Text that the user types into a cell that shows a change leaves the cell its ExpressionUUID: it is told as a change
   of the cell once, and the model reads the cell again before WriteCells replaces its content, so the text is not
   lost. A cell that shows a change as it was shown (c1) is not told, nor a generated cell (c4) whose content changed
   by itself (dynamic content), whose content the tools don't replace. *)
VerificationTest[
    nbtWithFE @ Module[ { original, title, shown, typed, output },
        nbt[ "ReadCells", <| "cells" -> "c1-c6" |> ];
        original = Cell[ "Equations of motion", "Section" ];
        title    = Cell[ "Hamiltonian Dynamics", "Title", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Hamiltonian Mechanics", "Title" ] ] ];
        shown    = Cell[ "Equations of rest", "Section", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, original ] ];
        typed    = Cell[ "Equations of rest, typed", "Section", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, original ] ];
        output   = Cell[ BoxData @ #, "Output", CellTags -> { "NotebookDiff", "NotebookDiffInserted" } ] &;
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, { 1 -> { "u1", title }, 4 -> { "u4", output[ "43" ] }, 5 -> { "u5", typed } } ];
        Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs = <|
            { None, $nbtSource } -> <|
                "Order" -> $nbtSourceCells[[ All, 1 ]],
                "Cells" -> <|
                    "u1" -> <| "Kind" -> "Changed", "Cell" -> title, "Of" -> "u1" |>,
                    "u4" -> <| "Kind" -> "Inserted", "Cell" -> output[ "42" ], "Of" -> "u4" |>,
                    "u5" -> <| "Kind" -> "Changed", "Cell" -> shown, "Of" -> "u5" |>
                |>
            |>
        |>;
        {
            nbtWriteCells[ "<cell id='c5'>\nEquations of rest\n</cell>" ],
            nbt[ "ReadCells", <| "cells" -> "c5" |> ],
            nbtWriteCells[ "<cell id='c5'>\nEquations of rest, typed and kept\n</cell>" ]
        }
    ],
    {
        "Notebook abcdef11: The user changed cells that showed your changes: c5. Read them again before you change them.

c5 has not been shown whole in this chat (only cut, or as a line of an outline or a search), so its content is not replaced: read it with ReadCells first (full: true shows a long cell whole), or change a part of it with EditInCell. Nothing was written.",
        "<cell id='c5' style='Section'>
Equations of rest, typed
</cell>",
        "Wrote to abcdef11: changed c5."
    },
    TestID -> "NotebookTools-ShownChanges-Typed"
]

(* What the user did after the last result is taken in when the turn ends: the cell that they accepted (u5z) keeps its
   id in the next turn. The model is not told, since its turn has ended. *)
VerificationTest[
    nbtWithFE @ Module[ { host },
        nbt[ "GetOutline" ];
        host = Cell[ "Equations of rest", "Section", CellTags -> { "NotebookDiff" }, CellDiff -> FE`CellDiffData[ 1, Cell[ "Equations of motion", "Section" ] ] ];
        $nbtSources[ $nbtSource ] = ReplacePart[ $nbtSourceCells, 5 -> { "u5z", Cell[ "Equations of rest", "Section" ] } ];
        Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs = <|
            { None, $nbtSource } -> <| "Order" -> $nbtSourceCells[[ All, 1 ]], "Cells" -> <| "u5" -> <| "Kind" -> "Changed", "Cell" -> host, "Of" -> "u5" |> |> |>
        |>;
        {
            nbtShow[ ],
            $nbtFinished,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs,
            nbt[ "ReadCells", <| "cells" -> "c5" |> ]
        }
    ],
    {
        { },
        { { $nbtSource, None } },
        <| |>,
        "<cell id='c5' style='Section'>
Equations of rest
</cell>"
    },
    TestID -> "NotebookTools-ShownChanges-EndOfTurn"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Calls*)

(* A WriteCells call written by a model with the Simple tool method: cells is text of several lines, and the
   parameters that the call leaves out are "" *)
VerificationTest[
    nbtWithFE @ Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
        Block[ { Wolfram`Chatbook`Common`$selectedTools = $nbtTools },
            {
                nbtRespond[ "I'll add a cell.\n/nb_write\ncells: <cell id='c5'/>\n<cell style='Text'>\nA backslash \\\\ and \[Alpha]: done.\n</cell>\nevaluate: false" ],
                nbtCells[ ][[ 6 ]],
                nbtRespond[ "/nb_edit\nc6\n[{\"oldText\": \"f[x]\", \"newText\": \"g[\\\"y\\\"]\"}]" ],
                Developer`ReadRawJSONString[ nbtRespond[ "/nb_list" ] ][ "snapshots" ][[ All, "edited" ]]
            }
        ]
    ],
    {
        "Wrote to abcdef11: new c7 (Text) after c5.",
        Cell[ "A backslash \\ and \[Alpha]: done.", "Text" ],
        "Edited c6 of abcdef11. It now reads:\n<cell id='c6' style='Input'>\ng[\"y\"]\n</cell>",
        { True }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SimpleToolCalls"
]

(* ReadCells calls written with the Simple tool method: a value without a name is cells, the first parameter, which is
   where a model writes the cells it wants or "selection". The selection is read from the chat's notebook settings,
   which this made-up chat doesn't have (Tests/Context.wlt has the read itself: CellSyntax-SameAsTools). *)
VerificationTest[
    nbtWithFE @ Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
        Block[ { Wolfram`Chatbook`Common`$selectedTools = $nbtTools },
            {
                Lookup[ Association @ Last[ Wolfram`Chatbook`Common`simpleToolRequestParser @ "/nb_cells\nc5" ][ "ParameterValues" ], "cells" ],
                nbtRespond[ "/nb_cells\nc5" ],
                nbtRespond[ "I'll look.\n/nb_cells\nselection" ]
            }
        ]
    ],
    {
        "c5",
        "<cell id='c5' style='Section'>\nEquations of motion\n</cell>",
        "cells \"selection\" needs a chat: there is no user notebook to read here."
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-SimpleToolCalls-ReadCells"
]

(* A native WriteCells call written as a Simple tool call (the hybrid tool method) is read back as the same call. A
   parameter that the tool does not have (models give after as one) is left out, and is no text of the cells. *)
VerificationTest[
    Internal`InheritedBlock[ { Wolfram`Chatbook`Tools`Private`$toolBox },
        Block[ { Wolfram`Chatbook`Common`$selectedTools = $nbtTools },
            With[ { native = LLMToolRequest[ "write_cells", <| "cells" -> "<cell id='c5'/>\n<cell style='Input'>\nx = 1;\nx + 1\n</cell>", "after" -> "c26", "evaluate" -> True |> ] },
                KeyTake[
                    Association @ Last[
                        Wolfram`Chatbook`Common`simpleToolRequestParser @ Block[
                            {
                                Wolfram`Chatbook`$ChatHandlerData         = <| "ChatNotebookSettings" -> <| "ToolMethod" -> "Simple" |> |>,
                                Wolfram`Chatbook`Common`$receivedToolCall = False
                            },
                            Wolfram`Chatbook`LLMUtilities`Private`toolRequestToString @ native
                        ]
                    ][ "ParameterValues" ],
                    { "cells", "notebook", "evaluate", "after" }
                ]
            ]
        ]
    ],
    <| "cells" -> "<cell id='c5'/>\n<cell style='Input'>\nx = 1;\nx + 1\n</cell>", "notebook" -> "", "evaluate" -> "True" |>,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-HybridToolCall"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Front End*)

(* The real operations on a hidden copy of a notebook (a stand-in for a snapshot: it has the ExpressionUUIDs of its
   source): a cell that is replaced keeps its ExpressionUUID, new cells get the ones they are written with, and a cell
   that is moved keeps its own. A write that names a cell that is not there fails. Needs CellObjects with
   ExpressionUUIDs. *)
VerificationTest[
    UsingFrontEnd @ Module[ { source, copy, fe, uuids, u, a, b, result },
        fe = Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd;
        WithCleanup[
            source = NotebookPut @ Notebook @ {
                Cell[ "A title", "Title" ], Cell[ "A section", "Section" ], Cell[ "Some text", "Text" ],
                Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ], Cell[ BoxData @ "2", "Output" ]
            };
            copy = NotebookPut[ NotebookGet[ source, "IncludeUUIDs" -> True ], Visible -> False ];
            uuids[ ] := Replace[ fe[ "Cells", copy ], CellObject[ uuid_, ___ ] :> uuid, { 1 } ];
            u = uuids[ ];
            If[ ! MatchQ[ u, { __String } ],
                Missing[ "TestSkipped" ],
                { a, b } = { CreateUUID[ ], CreateUUID[ ] };
                result = fe[ "Write", copy, {
                    { "Replace", u[[ 3 ]], Cell[ "Other text", "Text", ExpressionUUID -> u[[ 3 ]] ] },
                    { "Insert", u[[ 2 ]], "After", { Cell[ "new", "Text", ExpressionUUID -> a ] } },
                    { "Insert", u[[ 1 ]], "Before", { Cell[ "first", "Text", ExpressionUUID -> b ] } },
                    { "Delete", { u[[ 5 ]] } },
                    { "Delete", { u[[ 4 ]] } },
                    { "Insert", u[[ 1 ]], "After", { Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", ExpressionUUID -> u[[ 4 ]] ] } }
                } ];
                {
                    u === Replace[ Cells @ source, CellObject[ uuid_, ___ ] :> uuid, { 1 } ],
                    result,
                    uuids[ ] === { b, u[[ 1 ]], u[[ 4 ]], u[[ 2 ]], a, u[[ 3 ]] },
                    fe[ "Read", copy, fe[ "Cells", copy ] ],
                    fe[ "Write", copy, { { "Replace", "not-there", Cell[ "x", "Text" ] } } ]
                }
            ],
            NotebookClose /@ { source, copy }
        ]
    ],
    Missing[ "TestSkipped" ] | {
        True,
        Null,
        True,
        {
            Cell[ "first", "Text", ___ ], Cell[ "A title", "Title", ___ ], Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", ___ ],
            Cell[ "A section", "Section", ___ ], Cell[ "new", "Text", ___ ], Cell[ "Other text", "Text", ___ ]
        },
        $Failed
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-Writes"
]

(* The writes of one call look up the notebook's cells with one Cells call, also those that name cells that an earlier
   write of the call wrote: a replaced cell, new cells and a moved cell (GH#1912). The writes go to a copy, as they go
   to a snapshot, and leave the source as it was: the old CellObject of a cell that was written would resolve to the
   source's cell with its ExpressionUUID. *)
VerificationTest[
    UsingFrontEnd @ Module[ { fe, source, nb, u, a, b, c, calls = 0, result },
        fe = Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd;
        WithCleanup[
            source = NotebookPut[
                Notebook @ Flatten @ Table[
                    { Cell[ BoxData @ RowBox @ { ToString @ i, "+", "1" }, "Input" ], Cell[ BoxData @ ToString[ i + 1 ], "Output" ] },
                    { i, 30 }
                ],
                Visible -> False
            ];
            nb = NotebookPut[ NotebookGet[ source, "IncludeUUIDs" -> True ], Visible -> False ];
            u = Replace[ fe[ "Cells", nb ], CellObject[ uuid_, ___ ] :> uuid, { 1 } ];
            If[ ! MatchQ[ u, { __String } ],
                Missing[ "TestSkipped" ],
                { a, b, c } = Table[ CreateUUID[ ], 3 ];
                result = Internal`InheritedBlock[ { Cells },
                    Unprotect @ Cells;
                    PrependTo[ DownValues @ Cells, HoldPattern @ Cells[ ___ ] /; (calls++; False) :> Null ];
                    Protect @ Cells;
                    fe[ "Write", nb, Join[
                        { "Delete", { # } } & /@ u[[ 4 ;; ;; 2 ]],
                        {
                            { "Replace", u[[ 1 ]], Cell[ BoxData[ "changed" ], "Input", ExpressionUUID -> u[[ 1 ]] ] },
                            { "Insert", u[[ 1 ]], "After", { Cell[ "a", "Text", ExpressionUUID -> a ] } },
                            { "Insert", a, "After", { Cell[ "b", "Text", ExpressionUUID -> b ] } },
                            { "Delete", { u[[ 3 ]] } },
                            { "Insert", u[[ 1 ]], "Before", { Cell[ BoxData @ RowBox @ { "2", "+", "1" }, "Input", ExpressionUUID -> u[[ 3 ]] ] } },
                            { "Insert", u[[ 3 ]], "After", { Cell[ "c", "Text", ExpressionUUID -> c ] } }
                        }
                    ] ]
                ];
                {
                    result,
                    calls,
                    Replace[ fe[ "Cells", nb ], CellObject[ uuid_, ___ ] :> uuid, { 1 } ] === Join[ { u[[ 3 ]], c, u[[ 1 ]], a, b, u[[ 2 ]] }, u[[ 5 ;; ;; 2 ]] ],
                    First /@ fe[ "Read", nb, Take[ fe[ "Cells", nb ], 6 ] ],
                    Replace[ Cells @ source, CellObject[ uuid_, ___ ] :> uuid, { 1 } ] === u,
                    First /@ NotebookRead @ Take[ Cells @ source, 3 ]
                }
            ],
            NotebookClose /@ { source, nb }
        ]
    ],
    Missing[ "TestSkipped" ] | {
        Null,
        1,
        True,
        { BoxData @ RowBox @ { "2", "+", "1" }, "c", BoxData[ "changed" ], "a", "b", BoxData[ "2" ] },
        True,
        { BoxData @ RowBox @ { "1", "+", "1" }, BoxData[ "2" ], BoxData @ RowBox @ { "2", "+", "1" } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-WriteLookups-GH#1912"
]

(* The tools on a real notebook, with only the snapshot made up (a hidden copy): the notebook is read as it is, an
   edit and new cells end up in the snapshot, and the notebook then shows the two changes as CellDiff's cells, with
   CellDiff's toolbar once the turn ends. The notebook can be edited while it shows them: a cell that shows a change
   keeps the original (Some text), and the toolbar stays the one that it has. A new notebook is shown as a notebook
   that is visible. *)
VerificationTest[
    Module[ { source, copies = { }, listed, id },
        nbtRealFE[ copies,
            WithCleanup[
                source = NotebookPut @ Notebook @ { Cell[ "A title", "Title" ], Cell[ "Some text", "Text" ] };
                If[ ! nbtShowsDiffQ @ source,
                    Missing[ "TestSkipped" ],
                    listed = SelectFirst[ Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "notebooks" ], StringStartsQ[ source[[ 2 ]], #[ "id" ] ] & ];
                    id     = listed[ "id" ];
                    nbtWithoutID[ id, {
                        KeyDrop[ listed, { "id", "title" } ],
                        nbt[ "OpenNotebook", <| "notebook" -> id |> ],
                        nbtEditCell[ "c2", "Some" -> "More", "notebook" -> id ],
                        nbtWriteCells[ "<cell style='Text' before='c1'>\nA preface\n</cell>" ],
                        First /@ NotebookRead @ Cells @ First @ copies,
                        nbtShow[ ],
                        { ! FreeQ[ NotebookGet @ source, "More text" ], Length @ Cells[ source, CellTags -> "NotebookDiff" ] },
                        nbtWriteCells[ "<cell id='c2'>
More text, again
</cell>
" <> $nbtNew, "notebook" -> id ],
                        nbtShow[ ],
                        {
                            Length @ Cells[ source, CellTags -> "NotebookDiff" ],
                            Replace[ NotebookRead @ Cells[ source ][[ 3 ]], Cell[ new_, ___, _ -> FE`CellDiffData[ _, Cell[ old_, ___ ] ], ___ ] :> { new, old } ],
                            Length @ Cells[ source, AttachedCell -> True, CellTags -> "NotebookDiffToolbar" ]
                        },
                        nbt[ "OpenNotebook" ]; nbtWriteCells @ $nbtNew,
                        With[ { before = Notebooks[ ] },
                            {
                                nbtShow[ ],
                                With[ { new = Complement[ Notebooks[ ], before ] },
                                    copies = Join[ copies, new ];
                                    { First /@ NotebookRead @ Cells @ First @ new, AbsoluteCurrentValue[ First @ new, Visible ] }
                                ]
                            }
                        ]
                    } ]
                ],
                NotebookClose /@ Append[ copies, source ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        <| "file" -> Null, "modified" -> _, "cells" -> 2, "current" -> False, "snapshot" -> Null |>,
        _String? (StringEndsQ[ ": an open notebook, 2 cells.\n\n<cell id='c1' style='Title'>\nA title\n</cell>\n\n<cell id='c2' style='Text'>\nSome text\n</cell>" ]),
        "Edited c2 of ID. It now reads:\n<cell id='c2' style='Text'>\nMore text\n</cell>",
        "Wrote to ID: new c3 (Text) at the start.",
        { "A preface", "A title", "More text" },
        { },
        { True, 2 },
        "Wrote to ID: changed c2; new c4 (Text) at the end.",
        { },
        { 3, { "More text, again", "Some text" }, 1 },
        "Wrote to s1: new c1 (Text) at the end.",
        { { }, { { "New text" }, True } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-Tools"
]

(* The edits of each tool call shown right after it, in a real notebook: without CellDiff's toolbar until the turn
   ends. The user rejects the change of c2 with the cell's own control (which writes the original with another
   ExpressionUUID), and the next call's result says so; c2 keeps its id. A cell that shows a deletion is not listed. *)
VerificationTest[
    Module[ { source, copies = { }, id, show, toolbars },
        nbtRealFE[ copies,
            WithCleanup[
                source = NotebookPut @ Notebook @ { Cell[ "A title", "Title" ], Cell[ "Some text", "Text" ], Cell[ "Last", "Text" ] };
                If[ ! nbtShowsDiffQ @ source,
                    Missing[ "TestSkipped" ],
                    id       = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                    show     = Wolfram`Chatbook`Common`showToolCallEdits;
                    toolbars = Length @ Cells[ source, AttachedCell -> True, CellTags -> "NotebookDiffToolbar" ] &;
                    nbtWithoutID[ id, {
                        nbtEditCell[ "c2", "Some" -> "More", "notebook" -> id ],
                        show[ ]; Length @ Cells[ source, CellTags -> "NotebookDiff" ],
                        toolbars[ ],
                        With[ { cell = Cells[ source ][[ 2 ]] },
                            NotebookWrite[
                                cell,
                                Append[
                                    Wolfram`Chatbook`Tools`NotebookTools`Private`cellDiff[ "$rejectedCell" ][ NotebookRead @ cell ],
                                    ExpressionUUID -> CreateUUID[ ]
                                ]
                            ]
                        ];
                        nbt[ "WriteCells", <| "cells" -> "<cell id='c3' delete='true'/>", "notebook" -> id |> ],
                        show[ ]; First /@ NotebookRead @ Cells @ source,
                        toolbars[ ],
                        nbt[ "GetOutline", <| "notebook" -> id |> ],
                        nbtShow[ ]; toolbars[ ]
                    } ]
                ],
                NotebookClose /@ Append[ copies, source ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        "Edited c2 of ID. It now reads:
<cell id='c2' style='Text'>
More text
</cell>",
        1,
        0,
        _String? (StringMatchQ[
            "Notebook ID: The user rejected these changes that your calls made: the change of c2. " ~~
                "Those cells are as they were before. Don't make these changes again unless the user asks for them.

Wrote to ID: deleted c3."
        ]),
        { "A title", "Some text", "" | TextData[ "" ] },
        0,
        _String? (StringEndsQ[ "2 cells (id, style, start of content):
c1 (Title) A title
c2 (Text) Some text" ]),
        1
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-PerCall"
]

(* A notebook that shows the changes of an earlier turn with CellDiff's toolbar: the toolbar goes when the next turn
   shows a change, since a click on Accept All or Reject All would wait for the chat and then also resolve the new
   change, and a new one comes when the turn ends, which restores the notebook's own options as the first one did (its
   two buttons have one list of options each, not the earlier toolbar's in them). If the user resolves every change
   during a turn like that, the notebook gets its own options back when it ends, without the earlier toolbar. *)
VerificationTest[
    Module[ { source, copies = { }, id, show, toolbars, restore, levels },
        nbtRealFE[ copies,
            WithCleanup[
                source = NotebookPut @ Notebook @ { Cell[ "A title", "Title" ], Cell[ "Some text", "Text" ], Cell[ "Last", "Text" ] };
                If[ ! nbtShowsDiffQ @ source,
                    Missing[ "TestSkipped" ],
                    id       = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                    show     = Wolfram`Chatbook`Common`showToolCallEdits;
                    toolbars = Length @ Cells[ source, AttachedCell -> True, CellTags -> "NotebookDiffToolbar" ] &;
                    restore  = Wolfram`Chatbook`Tools`NotebookTools`Private`toolbarOptions @
                        Options[ source, { StyleDefinitions, NotebookDynamicExpression } ] &;
                    levels   = Count[
                        Options[ source, NotebookDynamicExpression ],
                        HoldPattern @ SetOptions[ _, { StyleDefinitions -> _, NotebookDynamicExpression -> _ } ],
                        Infinity
                    ] &;
                    {
                        Options[ source, StyleDefinitions ],
                        nbtEditCell[ "c2", "Some" -> "More", "notebook" -> id ]; show[ ]; nbtShow[ ]; toolbars[ ],
                        { restore[ ], levels[ ] },
                        nbtEditCell[ "c3", "Last" -> "First", "notebook" -> id ]; show[ ]; toolbars[ ],
                        Length @ Cells[ source, CellTags -> "NotebookDiff" ],
                        nbtShow[ ]; toolbars[ ],
                        { restore[ ], levels[ ] },
                        nbtEditCell[ "c1", "A title" -> "The title", "notebook" -> id ]; show[ ]; toolbars[ ],
                        (* the user accepts every change with the cells' own controls: *)
                        Scan[
                            NotebookWrite[
                                #,
                                Append[
                                    Wolfram`Chatbook`Tools`NotebookTools`Private`cellDiff[ "$acceptedCell" ][ NotebookRead @ # ],
                                    ExpressionUUID -> CreateUUID[ ]
                                ]
                            ] &,
                            Cells[ source, CellTags -> "NotebookDiff" ]
                        ];
                        nbtShow[ ];
                        { toolbars[ ], FreeQ[ Options[ source, NotebookDynamicExpression ], "NotebookDiffToolbar" ], Options[ source, StyleDefinitions ] }
                    }
                ],
                NotebookClose /@ Append[ copies, source ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        { StyleDefinitions -> sheet_ },
        1,
        { { StyleDefinitions -> sheet_, NotebookDynamicExpression -> _ }, 2 },
        0,
        2,
        1,
        { { StyleDefinitions -> sheet_, NotebookDynamicExpression -> _ }, 2 },
        0,
        { 0, True, { StyleDefinitions -> sheet_ } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-EarlierToolbar"
]

(* A move and an edit on a real notebook with cell groups, shown in the notebook (NotebookGet of a hidden notebook would
   leave out the cells after a cell that was written inside a cell group; the tools read the snapshot by its cells, and
   NotebookGet is left as it is). The moved cell shows as deleted at the old place and inserted at the new one, and the
   changed cell as changed: nothing else. *)
VerificationTest[
    Module[ { source, copies = { }, id },
        nbtRealFE[ copies,
            WithCleanup[
                source = NotebookPut @ Notebook @ {
                    Cell[ "A title", "Title" ], Cell[ "First section", "Section" ], Cell[ "one", "Text" ], Cell[ "two", "Text" ],
                    Cell[ "three", "Text" ], Cell[ "Second section", "Section" ], Cell[ "four", "Text" ], Cell[ "five", "Text" ]
                };
                If[ ! nbtShowsDiffQ @ source,
                    Missing[ "TestSkipped" ],
                    id = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                    nbtWithoutID[ id, {
                        nbt[ "OpenNotebook", <| "notebook" -> id |> ];
                        nbtEditCell[ "c7", "four" -> "FOUR", "notebook" -> id ];
                        nbtWriteCells[ "<cell id='c5' before='c3'/>" ],
                        nbtShow[ ],
                        Length @ Cells @ source,
                        Length /@ { Cells[ source, CellTags -> "NotebookDiff" ], Cells[ source, CellTags -> "NotebookDiffDeleted" ], Cells[ source, CellTags -> "NotebookDiffInserted" ] },
                        First /@ NotebookRead @ Cells[ source, CellTags -> "NotebookDiffInserted" ],
                        Attributes @ NotebookGet
                    } ]
                ],
                NotebookClose /@ Append[ copies, source ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        "Wrote to ID: moved c5.",
        { },
        9,
        { 3, 1, 1 },
        { "three" },
        { Protected, ReadProtected }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-Move"
]

(* An edit that only changes cell tags is applied by the comparison as it is: no cell is marked, and the notebook has
   the stylesheet and the dynamic expression that it had (the comparison sets its own). An edit of the content of a cell marks it, and the comparison's options stay until the
   user resolves it. *)
VerificationTest[
    Module[ { source, copies = { }, id, options },
        nbtRealFE[ copies,
            WithCleanup[
                source  = NotebookPut @ Notebook @ { Cell[ "A title", "Title" ], Cell[ "Some text", "Text", CellTags -> "old" ] };
                options = Options[ source, { StyleDefinitions, NotebookDynamicExpression } ];
                If[ ! nbtShowsDiffQ @ source,
                    Missing[ "TestSkipped" ],
                    id = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                    nbtWithoutID[ id, {
                        nbtWriteCells[ "<cell id='c2' CellTags='new'/>", "notebook" -> id ],
                        nbtShow[ ]; Length @ Cells[ source, CellTags -> "NotebookDiff" ],
                        Rest @ NotebookRead[ Cells[ source ][[ 2 ]] ],
                        Options[ source, { StyleDefinitions, NotebookDynamicExpression } ] === options,
                        nbtWriteCells[ "<cell id='c1' style='Chapter'/>", "notebook" -> id ];
                        nbtShow[ ]; Length @ Cells[ source, CellTags -> "NotebookDiff" ] > 0,
                        Options[ source, { StyleDefinitions, NotebookDynamicExpression } ] === options
                    } ]
                ],
                NotebookClose /@ Append[ copies, source ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | { "Wrote to ID: changed c2.", 0, Cell[ "Text", CellTags -> "new" ], True, True, False },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-NothingMarked"
]

(* The locks and the exclusions of real notebooks: a cell that is not deletable is edited in its place (the front end does
   not delete the old cell by itself, so there could be two) and stays locked, but it is not deleted. A message cell,
   which the stylesheet makes not editable, is deleted. A cell that the user excludes from chats is left out. The file
   of an open notebook that the user excluded from chats is not opened, also not by its name in another letter case
   where the file system takes that for the file, and neither is a file that is not open and says itself that it is
   excluded. *)
VerificationTest[
    Module[ { source, copies = { }, id, file, excluded },
        nbtRealFE[ copies,
            WithCleanup[
                source = NotebookPut @ Notebook @ {
                    Cell[ "A function", "Title" ], Cell[ "Documentation", "Section", Deletable -> False ],
                    Cell[ BoxData @ "\"A message\"", "Message", "MSG" ], Cell[ "Private", "Text" ], Cell[ "Last", "Text" ]
                };
                file = FileNameJoin @ { $TemporaryDirectory, "nbt-" <> CreateUUID[ ] <> ".nb" };
                Export[ file, Notebook @ { Cell[ "Secret", "Text" ] }, "NB" ];
                excluded = NotebookOpen[ file, Visible -> False ];
                If[ ! MatchQ[ Cells @ source, { CellObject[ _String, ___ ].. } ],
                    Missing[ "TestSkipped" ],
                    id = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                    CurrentChatSettings[ Cells[ source ][[ 4 ]], "ExcludeFromChat" ] = True;
                    nbtWithoutID[ id, {
                        StringMatchQ[
                            nbtWriteCells[ "<cell id='c2' delete='true'/>", "notebook" -> id ],
                            "Locked in " <> id <> " (\"" ~~ __ ~~ "\"): c2. A cell that the user or the author of the notebook made not editable is not changed, moved or deleted. One that is only not deletable can be changed in its place, but not moved or deleted. Nothing was written."
                        ],
                        copies,
                        nbtEditCell[ "c2", "Documentation" -> "Docs", "notebook" -> id ],
                        StringCases[ nbt[ "ReadCells", <| "notebook" -> id |> ], "<cell id='" ~~ i: WordCharacter.. :> i ],
                        nbtWriteCells[ "<cell id='c3' delete='true'/>", "notebook" -> id ],
                        nbtContents @ Last @ copies,
                        nbt[ "CloseNotebook" ],
                        SetOptions[ excluded, Visible -> True ];
                        CurrentChatSettings[ excluded, "ExcludeFromChat" ] = True;
                        StringEndsQ[ nbt[ "ReadCells", <| "notebook" -> file |> ], " is a notebook that the user excluded from AI chats, so it is not read or edited." ],
                        With[ { result = nbt[ "ReadCells", <| "notebook" -> ToUpperCase @ file |> ] },
                            {
                                StringFreeQ[ result, "Secret" ],
                                FileExistsQ @ ToUpperCase @ file === StringEndsQ[ result, " is a notebook that the user excluded from AI chats, so it is not read or edited." ]
                            }
                        ],
                        NotebookSave @ excluded;
                        NotebookClose @ excluded;
                        StringEndsQ[ nbt[ "OpenNotebook", <| "notebook" -> file |> ], " is a notebook that the user excluded from AI chats, so it is not read or edited." ],
                        Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots
                    } ]
                ],
                NotebookClose /@ Join[ copies, { source, excluded } ];
                DeleteFile @ file
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        True,
        { _NotebookObject },
        "Edited c2 of ID. It now reads:\n<cell id='c2' style='Section' options='Deletable -> False'>\nDocs\n</cell>",
        { "c1", "c2", "c3", "c5" },
        "Wrote to ID: deleted c3.",
        { "A function", { "Docs", False }, "Private", "Last" },
        "Closed ID; its edits were discarded.",
        True,
        { True, True },
        True,
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-LockedAndExcluded"
]

(* A change of a cell that is not deletable (by its own option, or by that of the notebook), shown in the notebook, also a
   second one in a later turn: there is one cell for it, or two if no editor shows the change (text that becomes code),
   and Reject All and Accept All leave one, which is as locked as before *)
VerificationTest[
    Module[ { source, copies = { }, id },
        nbtRealFE[ copies,
            Function[ { button, options },
                WithCleanup[
                    source = NotebookPut @ Notebook[
                        { Cell[ "A function", "Title", Deletable -> False ], Cell[ "Text", "Text", Deletable -> False ], Cell[ "Last", "Text" ] },
                        Sequence @@ options
                    ];
                    If[ ! nbtShowsDiffQ @ source,
                        Missing[ "TestSkipped" ],
                        id = ToLowerCase @ StringTake[ source[[ 2 ]], 8 ];
                        nbt[ "ReadCells", <| "notebook" -> id |> ];
                        nbtWriteCells[ "<cell id='c1'>\nA name\n</cell>\n<cell id='c2' style='Input'>\nx\n</cell>\n<cell id='c3'>\nEnd\n</cell>", "notebook" -> id ];
                        nbtShow[ ];
                        nbtEditCell[ "c1", "A name" -> "A title", "notebook" -> id ];
                        nbtShow[ ];
                        { Length @ Cells @ source, nbtResolveAll[ source, button ] }
                    ],
                    NotebookClose /@ Append[ copies, source ]
                ]
            ] @@@ { { "RejectAll", { } }, { "AcceptAll", { } }, { "AcceptAll", { Deletable -> False } } }
        ]
    ],
    { Missing[ "TestSkipped" ].. } | {
        { 4, { 0, { { "A function", False }, { "Text", False }, "Last" } } },
        { 4, { 0, { { "A title", False }, { BoxData[ "x" ], False }, "End" } } },
        { 4, { 0, { { "A title", False }, { BoxData[ "x" ], False }, "End" } } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-NotDeletable"
]

(* A notebook with cells that are not deletable, shown as a file is, with the two forms of CellDiff's comparison: the one
   that writes the cells that changed, and the one that writes all cells (here for a move). Each cell is there once, and
   stays locked. *)
VerificationTest[
    Module[ { source, copies = { }, fe, show },
        fe = Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd;
        show = Function[ showEdits, WithCleanup[
            source = NotebookPut @ Notebook @ {
                Cell[ "A function", "Title", Deletable -> False ], Cell[ "one", "Text" ], Cell[ "two", "Text", Deletable -> False ], Cell[ "three", "Text" ]
            };
            If[ ! nbtShowsDiffQ @ source,
                Missing[ "TestSkipped" ],
                showEdits @ NotebookRead[ Cells @ source, "IncludeUUIDs" -> True ];
                { nbtContents @ source, nbtResolveAll[ source, "RejectAll" ] }
            ],
            NotebookClose /@ Append[ copies, source ]
        ] ];
        nbtRealFE[ copies, {
            show @ Function[ cells, With[ { uuid = First @ First @ Cells @ source, copy = fe[ "Snapshot", source ] },
                fe[ "Write", copy, { { "Replace", uuid, ReplacePart[ First @ cells, 1 -> "A name" ] } } ];
                fe[ "ShowDiff", source, copy, { uuid } ]
            ] ],
            show @ Function[ cells, fe[ "ShowDiff", source, Notebook @ ReplacePart[ cells, { 3, 1 } -> "2" ][[ { 1, 3, 4, 2 } ]] ] ]
        } ]
    ],
    { Missing[ "TestSkipped" ].. } | {
        { { { "A name", False }, "one", { "two", False }, "three" }, { 0, { { "A function", False }, "one", { "two", False }, "three" } } },
        { { { "A function", False }, { "2", False }, "three", "one" }, { 0, { { "A function", False }, { "two", False }, "three", "one" } } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-NotDeletable-File"
]

(* A real notebook that is not editable, or not deletable, gets no new cell, and the snapshot that the call opened is
   closed again since nothing was written to it *)
VerificationTest[
    Module[ { sources, copies = { } },
        nbtRealFE[ copies,
            WithCleanup[
                sources = NotebookPut @ Notebook[ { Cell[ "Locked", "Title" ], Cell[ "Body", "Text" ] }, # -> False ] & /@ { Editable, Deletable };
                If[ ! AllTrue[ sources, MatchQ[ Cells @ #, { CellObject[ _String, ___ ].. } ] & ],
                    Missing[ "TestSkipped" ],
                    Function[ source,
                        {
                            nbtWriteCells[ "<cell style='Text' after='c1'>\nNew text\n</cell>", "notebook" -> ToLowerCase @ StringTake[ source[[ 2 ]], 8 ] ],
                            Keys @ Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots
                        }
                    ] /@ sources
                ],
                NotebookClose /@ Join[ copies, sources ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        { _String? (StringEndsQ[ "\" is locked: the user or the author of the notebook made it not editable or not deletable, so no cell is added to it. Nothing was written." ]), { } },
        { _String? (StringEndsQ[ "\" is locked: the user or the author of the notebook made it not editable or not deletable, so no cell is added to it. Nothing was written." ]), { } }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-LockedNotebook-GH#1903"
]

(* Copies of a notebook file share the ExpressionUUID that the file has, the first element of their NotebookObjects
   (so do the notebooks that Export writes in one session). A notebook's id is the start of the UUID of its window, so
   each copy has its own id, and reading by that id reads that copy. The copies are visible: a hidden notebook is not
   listed. *)
VerificationTest[
    Module[ { dir, files, nb, opened = { }, copies = { }, listed, ids },
        nbtRealFE[ copies,
            WithCleanup[
                dir   = CreateDirectory[ ];
                files = FileNameJoin @ { dir, # } & /@ { "nbt-1910.nb", "nbt-1910 - Copy.nb" };
                nb    = NotebookPut @ Notebook @ { Cell[ "Homework", "Title" ], Cell[ "Problem 1", "Text" ] };
                NotebookSave[ nb, First @ files ];
                NotebookClose @ nb;
                CopyFile @@ files;
                opened = NotebookOpen /@ files;
                If[ ! MatchQ[ opened, { NotebookObject[ _String, _String, ___ ].. } ],
                    Missing[ "TestSkipped" ],
                    (* tells the copy from the original *)
                    NotebookWrite[ Last @ Cells @ Last @ opened, Cell[ "Problem 2", "Text" ] ];
                    (* found by title: ListNotebooks gives the files with forward slashes on Windows *)
                    listed = Developer`ReadRawJSONString[ nbt[ "ListNotebooks" ] ][ "notebooks" ];
                    ids    = Lookup[ AssociationThread[ listed[[ All, "title" ]] -> listed[[ All, "id" ]] ], FileNameTake /@ files ];
                    {
                        ids,
                        StringCases[ nbt[ "ReadCells", <| "notebook" -> # |> ], "Problem " ~~ DigitCharacter ] & /@ ids
                    }
                ],
                NotebookClose /@ Join[ copies, opened ];
                DeleteDirectory[ dir, DeleteContents -> True ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | { { a_String, b_String } /; a =!= b, { { "Problem 1" }, { "Problem 2" } } },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-CopiedFile-GH#1910"
]

(* A notebook that the user closed during the turn while a copy of its file is open. The front end resolves the
   NotebookObject of the closed notebook to the copy, by the ExpressionUUID that the file has, so the edits are not
   shown: the snapshot is closed and its edits are discarded, as for a closed notebook without a copy, and the copy is
   left as it is (GH#1968). *)
VerificationTest[
    Module[ { dir, files, nb, opened = { }, copies = { }, id },
        nbtRealFE[ copies,
            WithCleanup[
                dir   = CreateDirectory[ ];
                files = FileNameJoin @ { dir, # } & /@ { "nbt-1968.nb", "nbt-1968 - Copy.nb" };
                nb    = NotebookPut @ Notebook @ { Cell[ "Homework", "Title" ], Cell[ "Problem 1", "Text" ] };
                NotebookSave[ nb, First @ files ];
                NotebookClose @ nb;
                CopyFile @@ files;
                opened = NotebookOpen /@ files;
                If[ ! MatchQ[ opened, { NotebookObject[ _String, _String, ___ ].. } ] || ! nbtShowsDiffQ @ First @ opened,
                    Missing[ "TestSkipped" ],
                    id = ToLowerCase @ StringTake[ opened[[ 1, 2 ]], 8 ];
                    nbtWithoutID[ id, {
                        nbtEditCell[ "c2", "Problem" -> "Task", "notebook" -> id ],
                        NotebookClose @ First @ opened;
                        nbtShow[ ],
                        Cells[ Last @ opened, CellTags -> "NotebookDiff" ],
                        First /@ NotebookRead @ Cells @ Last @ opened
                    } ]
                ],
                NotebookClose /@ Intersection[ Join[ copies, opened ], Notebooks[ ] ];
                DeleteDirectory[ dir, DeleteContents -> True ]
            ]
        ]
    ],
    Missing[ "TestSkipped" ] | {
        "Edited c2 of ID. It now reads:\n<cell id='c2' style='Text'>\nTask 1\n</cell>",
        { },
        { },
        { "Homework", "Problem 1" }
    },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-ClosedWithCopy-GH#1968"
]

(* Whether a notebook is still open is told by its window. The NotebookObject of a closed notebook is resolved to an
   open copy of its file, so its cells can't tell (GH#1968). Nothing is compared, so this runs before 16.0 too. *)
VerificationTest[
    Module[ { dir, files, nb, opened = { } },
        UsingFrontEnd @ WithCleanup[
            dir   = CreateDirectory[ ];
            files = FileNameJoin @ { dir, # } & /@ { "nbt-1968.nb", "nbt-1968 - Copy.nb" };
            nb    = NotebookPut @ Notebook @ { Cell[ "Problem 1", "Text" ] };
            NotebookSave[ nb, First @ files ];
            NotebookClose @ nb;
            CopyFile @@ files;
            opened = NotebookOpen /@ files;
            If[ ! MatchQ[ opened, { NotebookObject[ _String, _String, ___ ].. } ],
                Missing[ "TestSkipped" ],
                NotebookClose @ First @ opened;
                Wolfram`Chatbook`Tools`NotebookTools`Private`notebookFrontEnd[ "Open", # ] & /@ opened
            ],
            NotebookClose /@ Intersection[ opened, Notebooks[ ] ];
            DeleteDirectory[ dir, DeleteContents -> True ]
        ]
    ],
    Missing[ "TestSkipped" ] | { False, True },
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-OpenWindow-GH#1968"
]

(* Save As gives a saved notebook a new NotebookObject that keeps its window, so it is the same source as before
   (GH#2021). Nothing is compared, so this runs before 16.0 too. *)
VerificationTest[
    Module[ { dir, files, before, after },
        UsingFrontEnd @ WithCleanup[
            dir    = CreateDirectory[ ];
            files  = FileNameJoin @ { dir, # } & /@ { "nbt-2021.nb", "nbt-2021 - Copy.nb" };
            before = NotebookPut @ Notebook @ { Cell[ "Problem 1", "Text" ] };
            NotebookSave[ before, First @ files ];
            NotebookSave[ before, Last @ files ];
            after = SelectFirst[ Notebooks[ ], Quiet @ NotebookFileName @ # === Last @ files &, None ];
            If[ ! MatchQ[ before, NotebookObject[ _String, _String, ___ ] ],
                Missing[ "TestSkipped" ],
                Wolfram`Chatbook`Tools`NotebookTools`Private`sameSourceQ[ before, after ]
            ],
            NotebookClose /@ Intersection[ { before, after }, Notebooks[ ] ];
            DeleteDirectory[ dir, DeleteContents -> True ]
        ]
    ],
    Missing[ "TestSkipped" ] | True,
    SameTest -> MatchQ,
    TestID   -> "NotebookTools-FrontEnd-SaveAs-GH#2021"
]

(* :!CodeAnalysis::EndBlock:: *)
