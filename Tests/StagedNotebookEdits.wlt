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

(* Tests for the notebook tools without snapshots (Tools/StagedNotebookEdits.wl), with the tools, a real notebook and the
   real front end: a turn's edits are collected in a hidden copy, and only Apply writes them to the notebook. The flow works
   in every front end if $stagedEdits is True, so the tests run everywhere. That Apply is one step of Undo can't be seen
   here: it depends on the button that does it. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    ClearAll[ snt, sntCheckbox, sntWrite, sntFix, sntWithNotebook, sntChat, sntEndTurn, sntButtons, sntClick, sntContents, sntBars, sntBarText, sntReview, sntUser ];

    $sntTools = AssociationMap[ Wolfram`Chatbook`$DefaultTools, { "GetOutline", "ReadCells", "OpenNotebook", "EditInCell", "WriteCells", "CloseNotebook" } ];

    (* What a tool gives the model: its result, or the text of its error *)
    snt[ name_String, args_Association: <| |> ] := Replace[ $sntTools[ name ][ args ], KeyValuePattern[ "String" -> text_String ] :> text ];
    sntWrite[ cells_String ] := snt[ "WriteCells", <| "cells" -> cells |> ];
    sntFix[ cell_String, old_String -> new_String ] := snt[ "EditInCell", <| "cell" -> cell, "edits" -> { <| "oldText" -> old, "newText" -> new |> } |> ];

    (* Evaluates with a new notebook of these cells as the user's only notebook, in the chat "chat1", with nothing left
       of the tools' state or of other notebooks afterwards, and with no "AutoApplyNotebookEdits" of the session or
       $FrontEnd. The notebook is $snt. *)
    sntWithNotebook // Attributes = { HoldRest };
    sntWithNotebook[ cells_List, eval_ ] := UsingFrontEnd @ Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits      = True,
            Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks   = $sntListed &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`userNotebook      = $snt &,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots        = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshotCount    = 0,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables       = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs       = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$copiedCells      = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$pendingEdits     = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$editNotes        = <| |>,
            Wolfram`Chatbook`$ChatHandlerData                              = <| "ChatNotebookSettings" -> <| "ConversationUUID" -> "chat1" |> |>,
            $snt, $sntListed, $sntBefore = Notebooks[ ]
        },
        WithCleanup[
            $snt       = NotebookPut @ Notebook @ cells;
            $sntListed = { <| "NotebookObject" -> $snt, "ID" -> "abcdef11", "Title" -> "Test", "File" -> None, "Modified" -> False |> };
            WithoutGlobalChatSetting[ "AutoApplyNotebookEdits", eval ],
            NotebookClose /@ Complement[ Notebooks[ ], $sntBefore ]
        ]
    ];

    sntChat // Attributes = { HoldRest };
    sntChat[ id_String, eval_ ] :=
        Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> <| "ConversationUUID" -> id |> |> }, eval ];

    (* What follows a tool call and a turn in a chat. Gives the number of hidden copies before and after. *)
    sntEndTurn[ ] := {
        Wolfram`Chatbook`Common`showToolCallEdits[ ]; Length @ Complement[ Notebooks[ ], $sntBefore, { $snt } ],
        Wolfram`Chatbook`Common`showChatEdits[ ]; Length @ Complement[ Notebooks[ ], $sntBefore, { $snt } ]
    };

    (* Evaluates what a button of the notebook's bar does *)
    sntButtons[ ] := sntButtons @ sntBars[ ];
    sntButtons[ cells_ ] := Cases[
        NotebookRead @ cells,
        HoldPattern[ ButtonFunction :> f_ ] :> HoldComplete @ f,
        Infinity
    ];
    sntClick[ action_String ] := ReleaseHold @ FirstCase[ sntButtons[ ], button_ /; ! FreeQ[ button, action ] ];

    sntBars[ ] := Cells[ $snt, AttachedCell -> True, CellTags -> "NotebookEditsBar" ];
    sntContents[ ] := First /@ NotebookRead @ Cells @ $snt;

    (* The texts of the bar without its title and its buttons, or of the notice after Apply *)
    sntBarText[ ] := DeleteCases[
        Cases[
            DeleteCases[ NotebookRead @ Cells[ $snt, AttachedCell -> True ], TagBox[ _TooltipBox, ___ ], Infinity ],
            text_String /; StringStartsQ[ text, "\"" ] :> StringTrim[ text, "\"" ],
            Infinity
        ],
        "AI Assistant proposes edits to this notebook"
    ];

    (* The review window's labels, without the notes after them, and the contents of its cells *)
    sntReview[ ] := (
        sntClick[ "Review" ];
        Replace[
            NotebookRead @ Cells @ First @ Complement[ Notebooks[ ], $sntBefore, { $snt } ],
            Cell[ TextData @ { StyleBox[ content_String, FontWeight -> "DemiBold", ___ ], _ } | BoxData[ content_ ] | content_, ___ ] :> content,
            { 1 }
        ]
    );

    (* What the user does to a cell or after it *)
    sntUser[ "InsertAfter", n_Integer, cell_ ] := (SelectionMove[ Cells[ $snt ][[ n ]], After, Cell ]; NotebookWrite[ $snt, cell ]);
    sntUser[ "Type", n_Integer, text_String ] := (SelectionMove[ Cells[ $snt ][[ n ]], After, CellContents ]; NotebookWrite[ $snt, text ]);
    sntUser[ "Rewrite", n_Integer, text_String ] := (SelectionMove[ Cells[ $snt ][[ n ]], All, CellContents ]; NotebookWrite[ $snt, text ]);
    sntUser[ "Delete", n_Integer ] := NotebookDelete @ Cells[ $snt ][[ n ]];
    (* Cut and paste can keep the ExpressionUUID *)
    sntUser[ "Move", n_Integer -> m_Integer ] := With[ { cell = NotebookRead[ Cells[ $snt ][[ n ]], "IncludeUUIDs" -> True ] },
        sntUser[ "Delete", n ];
        sntUser[ "InsertAfter", m, cell ]
    ];
    (* An evaluation labels the cell and replaces its output by another cell *)
    sntUser[ "Evaluate", n_Integer, output_String ] := (
        SetOptions[ Cells[ $snt ][[ n ]], CellLabel -> "In[9]:=" ];
        NotebookDelete @ Cells[ $snt ][[ n + 1 ]];
        sntUser[ "InsertAfter", n, Cell[ BoxData @ output, "Output", CellLabel -> "Out[9]=" ] ]
    );

    $sntCells = {
        Cell[ "Title", "Title" ],
        Cell[ "The first text", "Text" ],
        Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ],
        Cell[ "The last text", "Text" ]
    };
    $sntLeftOut        = "Left out, because of your own changes";
    $sntLeftOutDeleted = "Left out, because you deleted this cell";
    $sntPartlyApplied  = "The edits are applied, but not all of them";

    $sntWaiting   = "Notebook abcdef11: The user has not applied your earlier edits yet.*";
    $sntApplied   = "Notebook abcdef11: The user applied the edits of your earlier turn.*";
    $sntDiscarded = "Notebook abcdef11: The user discarded the edits of your earlier turn.*";

    (* An input and its output twice, and an evaluation that gives newx for x *)
    $sntCode = { Cell[ BoxData[ "x" ], "Input" ], Cell[ BoxData[ "1" ], "Output" ], Cell[ BoxData[ "y" ], "Input" ], Cell[ BoxData[ "2" ], "Output" ] };
    sntEvaluating // Attributes = { HoldFirst };
    sntEvaluating[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$selectedTools  = <| "WolframLanguageEvaluator" -> True |>,
            Wolfram`Chatbook`Common`evaluateToCells = <| "Cells" -> { Cell[ BoxData[ "new" <> # ], "Output" ] }, "Left" -> { } |> &
        },
        eval
    ];
    Null,
    Null,
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Gating*)

(* This flow is used, and the notebook tools are supported, where the front end makes no snapshots: before 16.0, where it
   is not asked, and in the stock 16.0.0. Not in the cloud or without a front end. *)
VerificationTest[
    UsingFrontEnd @ Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`snapshotPacketQ, $sntProbes = 0 },
        Wolfram`Chatbook`Tools`NotebookTools`Private`snapshotPacketQ[ ] := ($sntProbes++; $sntPacket);
        Module[ { staged },
            staged[ cloud_, frontEnd_, version_, packet_ ] := Block[
                { $CloudEvaluation = cloud, $FrontEnd = frontEnd, Wolfram`Chatbook`Common`sufficientVersionQ = (version >= # &), $sntPacket = packet },
                { Wolfram`Chatbook`Tools`NotebookTools`Private`$stagedEdits, Wolfram`Chatbook`Tools`NotebookTools`notebookToolsSupportedQ[ ] }
            ];
            {
                staged[ False, $FrontEnd, 15.0, False ], $sntProbes,
                staged[ False, $FrontEnd, 16.0, False ],
                staged[ False, $FrontEnd, 16.0, True ],
                staged[ True, $FrontEnd, 15.0, False ],
                staged[ False, Null, 15.0, False ]
            }
        ]
    ],
    { { True, True }, 0, { True, True }, { False, True }, { False, False }, { False, False } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Gating"
]

(* As NotebookTools-SharedNames: the only names of Common that the file defines are those that it is there to define *)
VerificationTest[
    Select[
        StringCases[
            ReadString @ FileNameJoin @ { DirectoryName[ $TestFileName, 2 ], "Source", "Chatbook", "Tools", "StagedNotebookEdits.wl" },
            StartOfLine ~~ name: (WordCharacter | "$").. ~~ " // beginDefinition" :> name
        ],
        Names[ "Wolfram`Chatbook`Tools`NotebookTools`Private`" <> # ] === { } &
    ],
    { "undoTurnEdits", "notebookEditsAction" },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-SharedNames"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Apply*)

(* Several calls of a turn go to one hidden copy. The notebook stays as it is until Apply, which makes it what the
   model's last read of the copy showed, with the same cell ids. The model learns of it once. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { before, read, turn, untouched, after },
        before = NotebookRead @ Cells @ $snt;
        snt[ "EditInCell", <| "cell" -> "c2", "edits" -> { <| "oldText" -> "first", "newText" -> "second" |> } |> ];
        Wolfram`Chatbook`Common`showToolCallEdits[ ];
        sntWrite[ "<cell style='Text' after='c1'>\nNew text\n</cell>\n<cell id='c3' delete='true'/>\n<cell id='c4' before='c1'/>" ];
        read      = snt[ "ReadCells" ];
        turn      = sntEndTurn[ ];
        untouched = NotebookRead @ Cells @ $snt === before;
        sntClick[ "Apply" ];
        after     = snt[ "ReadCells" ];
        {
            turn,
            untouched,
            sntContents[ ],
            StringMatchQ[ after, $sntApplied ],
            StringEndsQ[ after, read ],
            StringContainsQ[ snt[ "ReadCells" ], "applied" ],
            sntBars[ ]
        }
    ] ],
    { { 1, 0 }, True, { "The last text", "Title", "New text", "The second text" }, True, True, False, { } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply"
]

(* A cell that is not deletable is changed in its place, also one that the notebook locks, and is locked as before *)
VerificationTest[
    Table[
        sntWithNotebook[ Cell[ "Some text", "Text", ## ] & @@@ { { Deletable -> False }, { } },
            SetOptions[ $snt, options ];
            snt[ "ReadCells" ];
            {
                sntFix[ "c1", "Some" -> "More" ]; sntFix[ "c2", "Some" -> "Other" ]; sntEndTurn[ ]; sntClick[ "Apply" ];
                Rest /@ NotebookRead @ Cells @ $snt,
                sntContents[ ],
                StringContainsQ[ sntWrite[ "<cell id='c1' delete='true'/>" ], "Locked in " ]
            }
        ],
        { options, { { }, { Deletable -> False } } }
    ],
    { Repeated[ { { Cell[ "Text", OrderlessPatternSequence[ Deletable -> False, ___ ] ], Cell[ "Text", Except[ Deletable -> _ ]... ] }, { "More text", "Other text" }, True }, { 2 } ] },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-NotDeletable"
]

(* Cells that go before one that is not deletable: the writes move that one (inPlaceSets), in the next copy and at Apply *)
VerificationTest[
    sntWithNotebook[ { Cell[ "Locked", "Text", Deletable -> False ], Cell[ "a", "Text" ], Cell[ "b", "Text" ] },
        snt[ "ReadCells" ];
        sntWrite[ "<cell id='c2' before='c1'/>\n<cell id='c3' before='c1'/>" ];
        sntEndTurn[ ];
        sntFix[ "c2", "a" -> "A" ];
        sntEndTurn[ ];
        sntClick[ "Apply" ];
        { sntContents[ ], AbsoluteCurrentValue[ Cells @ $snt, Deletable ] }
    ],
    { { "A", "b", "Locked" }, { True, True, False } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-NotDeletable-Moves"
]

(* The sections of a definition notebook that are blocks (CellSyntax/StructuredNotebooks.wl), in the copy and at Apply. The
   checkboxes of a locked cell change in its place, and it is locked as before. *)
VerificationTest[
    sntCheckbox[ state_ ] := BoxData @ GridBox @ { { TemplateBox[ { CheckboxBox[ state, { False, "Images" } ], "\" \"", "Images" }, "RowDefault" ] } };
    sntWithNotebook[
        {
            Cell[ "Keywords", "Subsection", CellTags -> { "Keywords", "TemplateCellGroup" }, Editable -> False, Deletable -> False ],
            Cell[ "keyword 1", "Item", CellTags -> "DefaultContent" ],
            Cell[ "Categories", "Subsection", CellTags -> { "Categories", "TemplateCellGroup" }, Editable -> False, Deletable -> False ],
            Cell[ sntCheckbox @ False, "Output", CellTags -> { "Categories", "CheckboxCell" }, Editable -> False ]
        },
        SetOptions[ $snt, TaggingRules -> { "ResourceType" -> "Function", "ResourceCreateNotebook" -> True } ];
        snt[ "ReadCells" ];
        sntWrite[ "<cell id='Keywords'>\nrotation\nword order\n</cell>\n<cell id='Categories'>\n[x] Images\n</cell>" ];
        sntEndTurn[ ];
        sntWrite[ "<cell id='Keywords'>\n- rotation\n+ words\n</cell>" ];
        sntEndTurn[ ];
        {
            sntContents[ ][[ { 2, 4 } ]],
            sntClick[ "Apply" ]; sntContents[ ],
            AbsoluteCurrentValue[ Last @ Cells @ $snt, Editable ],
            Last @ StringSplit[ snt[ "ReadCells" ], "\n\n", 2 ]
        }
    ],
    {
        { "keyword 1", sntCheckbox @ False },
        { "Keywords", "words", "word order", "Categories", sntCheckbox[ "Images" ] },
        False,
        "<cell id='Keywords' format='Strings'>
words
word order
</cell>

<cell id='Categories' format='Checkboxes'>
[x] Images
</cell>"
    },
    SameTest -> SameQ,
    TestID   -> "StagedNotebookEdits-Apply-Structured"
]

(* Apply compares with the notebook as it is at the click. A cell that the user added stays. The user's version wins: an
   edit of a cell that the user has typed in, split, locked, cut and pasted or deleted since is left out, whether it
   changes, moves or deletes the cell. Review shows it (the user's version, then a changed one as proposed), the user is
   told after Apply, and the model later. *)
VerificationTest[
    sntWithNotebook[ Cell[ #, "Text" ] & /@ { "one", "my two", "my three", "my four", "my five", "my six", "my seven", "my eight", "nine" },
        Scan[ sntFix[ #, "my" -> "your" ] &, { "c2", "c5", "c6", "c7", "c8" } ];
        sntFix[ "c1", "one" -> "1" ];
        sntWrite[ "<cell id='c3' before='c1'/>\n<cell id='c4' delete='true'/>\n<cell style='Text' after='c2'>\nnew\n</cell>" ];
        sntEndTurn[ ];
        sntUser[ "Delete", 8 ];
        NotebookWrite[ Cells[ $snt ][[ 7 ]], Cell[ "my seven", "Text" ] ];
        SetOptions[ Cells[ $snt ][[ 6 ]], Deletable -> False ];
        SelectionMove[ Cells[ $snt ][[ 5 ]], After, CellContents ];
        Do[ SelectionMove[ $snt, Previous, Character ], 4 ];
        FrontEndTokenExecute[ $snt, "CellSplit" ];
        Scan[ sntUser[ "Type", #, "!" ] &, { 4, 3, 2 } ];
        sntUser[ "InsertAfter", 1, Cell[ "added", "Text" ] ];
        {
            sntReview[ ] /. { $sntLeftOut -> "Left out", $sntLeftOutDeleted -> "Left out, deleted" },
            sntClick[ "Apply" ]; sntContents[ ],
            sntBarText[ ],
            snt[ "ReadCells", <| "cells" -> "c1" |> ]
        }
    ],
    {
        {
            "Left out, deleted", "your seven", "Left out, deleted", "your eight",
            "Changed", "one", "1",
            "Left out", "my two!", "your two", "Added", "new", "Left out", "my three!", "Left out", "my four!",
            "Left out", "my ", "your five",
            "Left out", TextData @ { StyleBox[ "my ", __ ], "six" }, TextData @ { StyleBox[ "your ", __ ], "six" }
        },
        { "1", "added", "my two!", "new", "my three!", "my four!", "my ", "f", "ive", "my six", "my seven", "nine" },
        { $sntPartlyApplied, $sntLeftOut <> ": 7", "my two!", "my three!", "my four!", __ },
        _String? (StringContainsQ[ "applied" ~~ __ ~~ "Your earlier edits of c2, c3, c4, c5, c6, c7, c8 were left out" ])
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-UserWins"
]

(* A cell that the user moved stays at its new place, and an edit of it is left out *)
VerificationTest[
    sntWithNotebook[ Cell[ #, "Text" ] & /@ { "my one", "two", "three", "my four", "five" },
        Scan[ sntFix[ #, "my" -> "your" ] &, { "c1", "c4" } ];
        sntEndTurn[ ];
        sntUser[ "Move", 4 -> 1 ];
        sntUser[ "Move", 5 -> 1 ];
        { sntContents[ ], sntClick[ "Apply" ]; sntContents[ ], sntBarText[ ] }
    ],
    {
        { "my one", "five", "my four", "two", "three" },
        { "your one", "five", "my four", "two", "three" },
        { $sntPartlyApplied, $sntLeftOut <> ": 1", "my four" }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-UserMoved"
]

(* An evaluation by the user since is no change of the cell. Its newer output does not stay below code that the proposal
   changed and evaluated, and goes with a cell that it moves or deletes. A new cell after the old output comes after the
   newer one. Where the user typed in the cell, the edit is left out with its output. *)
VerificationTest[
    sntWithNotebook[ $sntCode, sntEvaluating[
        {
            snt[ "ReadCells" ];
            snt[ "WriteCells", <| "cells" -> "<cell id='c1'>\nX\n</cell>\n<cell id='c3'>\nY\n</cell>", "evaluate" -> True |> ]; sntEndTurn[ ];
            sntUser[ "Evaluate", 1, "u1" ]; sntUser[ "Evaluate", 3, "u2" ];
            sntUser[ "Type", 3, "z" ];
            sntReview[ ],
            sntClick[ "Apply" ]; sntContents[ ],
            sntWrite[ "<cell id='c1' after='c3'/>\n<cell id='c5' after='c1'/>\n<cell style='Text' after='c1'>\nnew\n</cell>" ]; sntEndTurn[ ];
            sntUser[ "Evaluate", 1, "u3" ];
            sntClick[ "Apply" ]; sntContents[ ],
            sntWrite[ "<cell id='c3' delete='true'/>" ]; sntEndTurn[ ];
            sntUser[ "Evaluate", 1, "u4" ];
            sntClick[ "Apply" ]; sntContents[ ]
        }
    ] ],
    {
        { "Changed", "x", "X", "Changed", "u1", "newX", $sntLeftOut, "yz", "Y" },
        BoxData /@ { "X", "newX", "yz", "u2" },
        { BoxData[ "yz" ], BoxData[ "u2" ], BoxData[ "X" ], BoxData[ "u3" ], "new" },
        { BoxData[ "X" ], BoxData[ "u3" ], "new" }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-Evaluated"
]

(* A cell whose edit is left out keeps the outputs that it has now next to it, wherever the proposal put them: the user
   changed and evaluated code that the proposal moves, typed in code that the proposal evaluated and wrote after, and typed
   in a text that an output was to go to *)
VerificationTest[
    sntEvaluating @ {
        sntWithNotebook[ $sntCode,
            sntWrite[ "<cell id='c3' before='c1'/>\n<cell id='c4' after='c3'/>" ]; sntEndTurn[ ];
            sntUser[ "Type", 3, "z" ]; sntUser[ "Evaluate", 3, "u" ];
            sntClick[ "Apply" ]; sntContents[ ]
        ],
        sntWithNotebook[ $sntCode,
            snt[ "ReadCells" ];
            snt[ "WriteCells", <| "cells" -> "<cell id='c1'>\nX\n</cell>", "evaluate" -> True |> ];
            sntWrite[ "<cell style='Text' after='c1'>\nnew\n</cell>" ]; sntEndTurn[ ];
            sntUser[ "Type", 1, "z" ];
            sntClick[ "Apply" ]; sntContents[ ]
        ],
        sntWithNotebook[ Append[ $sntCode, Cell[ "text", "Text" ] ],
            sntFix[ "c5", "text" -> "Text" ]; sntWrite[ "<cell id='c2' after='c5'/>" ]; sntEndTurn[ ];
            sntUser[ "Type", 5, "!" ];
            sntClick[ "Apply" ]; sntContents[ ]
        ]
    },
    {
        BoxData /@ { "x", "1", "yz", "u" },
        { BoxData[ "xz" ], BoxData[ "1" ], "new", BoxData[ "y" ], BoxData[ "2" ] },
        { BoxData[ "x" ], BoxData[ "1" ], BoxData[ "y" ], BoxData[ "2" ], "text!" }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-OutputsStayWithCell"
]

(* A cell that the user changed to what the proposal makes of it is not left out. If every edit is left out, neither the
   user nor the model is told that edits were applied. *)
VerificationTest[
    sntWithNotebook[ $sntCells,
        sntFix[ "c2", "first" -> "second" ]; sntEndTurn[ ];
        sntUser[ "Rewrite", 2, "The second text" ];
        {
            sntReview[ ],
            sntClick[ "Apply" ]; sntContents[ ][[ 2 ]], sntBarText[ ],
            sntFix[ "c2", "second" -> "third" ]; sntEndTurn[ ];
            sntUser[ "Type", 2, "!" ];
            sntClick[ "Apply" ]; sntContents[ ][[ 2 ]], sntBarText[ ],
            snt[ "ReadCells", <| "cells" -> "c1" |> ]
        }
    ],
    {
        { },
        "The second text", { },
        "The second text!", { "No edits were applied", $sntLeftOut <> ": 1", "The second text!" },
        _String? (StringStartsQ[ "Notebook abcdef11: None of the edits of your earlier turn were applied. Your earlier edits of c2 were left out" ])
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-NothingApplied"
]

(* Writes in closed cell groups open them: Apply closes them again *)
VerificationTest[
    sntWithNotebook[
        {
            Cell @ CellGroupData[ { Cell[ "One", "Section" ], Cell[ "a", "Text" ], Cell[ "b", "Text" ] }, Closed ],
            Cell @ CellGroupData[ { Cell[ "Two", "Section" ], Cell[ "c", "Text" ] }, Open ]
        },
        sntWrite[ "<cell style='Text' after='c2'>\nnew\n</cell>\n<cell id='c5' CellTags='x'/>" ];
        sntEndTurn[ ];
        sntClick[ "Apply" ];
        { sntContents[ ], AbsoluteCurrentValue[ Cells @ $snt, "CellGroupOpen" ] }
    ],
    { { "One", "a", "new", "b", "Two", "c" }, { Closed, Closed, Closed, Closed, Open, Open } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-ClosedGroups"
]

(* An empty notebook has no cell to write next to *)
VerificationTest[
    sntWithNotebook[ { },
        sntWrite[ "<cell style='Title'>\nOne\n</cell>\n<cell style='Text'>\nTwo\n</cell>" ];
        sntEndTurn[ ];
        sntClick[ "Apply" ];
        sntContents[ ]
    ],
    { "One", "Two" },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Apply-EmptyNotebook"
]

(* A turn that only reads, or whose edits leave the cells as they were offers nothing *)
VerificationTest[
    sntWithNotebook[ $sntCells,
        snt[ "ReadCells" ];
        sntFix[ "c2", "first" -> "second" ];
        sntFix[ "c2", "second" -> "first" ];
        { sntEndTurn[ ], sntBars[ ], Wolfram`Chatbook`Tools`NotebookTools`Private`$pendingEdits }
    ],
    { { 1, 0 }, { }, <| |> },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-NothingToOffer"
]

(* CloseNotebook does not drop the edits of an open notebook, neither those of the turn nor waiting ones that it read *)
VerificationTest[
    sntWithNotebook[ $sntCells,
        sntFix[ "c2", "first" -> "second" ];
        {
            StringContainsQ[ snt[ "CloseNotebook" ], "Your edits of it stay" ],
            sntEndTurn[ ]; Length @ sntBars[ ],
            snt[ "ReadCells" ]; snt[ "CloseNotebook" ]; sntEndTurn[ ];
            sntClick[ "Apply" ]; sntContents[ ][[ 2 ]]
        }
    ],
    { True, 1, "The second text" },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-CloseNotebook"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Discard*)

(* Discard leaves the notebook as it is. The model learns of it, and can't replace a cell as it only proposed it: it has
   to read the cell first. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { before, result },
        before = NotebookRead @ Cells @ $snt;
        snt[ "ReadCells" ];
        snt[ "EditInCell", <| "cell" -> "c2", "edits" -> { <| "oldText" -> "first", "newText" -> "second" |> } |> ];
        sntEndTurn[ ];
        sntClick[ "Discard" ];
        result = sntWrite[ "<cell id='c2'>\nOther text\n</cell>" ];
        {
            NotebookRead @ Cells @ $snt === before,
            sntBars[ ],
            StringMatchQ[ result, $sntDiscarded ],
            StringContainsQ[ result, "c2" ~~ __ ~~ "read" ],
            StringContainsQ[ snt[ "ReadCells" ], "The first text" ]
        }
    ] ],
    { True, { }, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Discard"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Later Turns*)

(* The chat's next turn goes on from the edits that the user has not applied, with their cell ids, and offers all of them
   together. A button of the earlier bar does nothing then. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { old, read, count, notes },
        sntWrite[ "<cell style='Text' after='c2'>\nNew text\n</cell>\n<cell id='c1' delete='true'/>\n<cell id='c4' before='c2'/>" ];
        sntEndTurn[ ];
        old   = sntButtons[ ];
        read  = snt[ "ReadCells" ];
        count = Length @ sntBars[ ];
        notes = snt[ "EditInCell", <| "cell" -> "c5", "edits" -> { <| "oldText" -> "New", "newText" -> "Newer" |> } |> ];
        sntEndTurn[ ];
        ReleaseHold @ old;
        {
            StringMatchQ[ read, $sntWaiting ],
            StringContainsQ[ read, "<cell id='c5' style='Text'>\nNew text\n</cell>" ],
            count,
            StringFreeQ[ notes, "not applied" ],
            Length @ sntBars[ ],
            sntContents[ ] === First /@ $sntCells,
            sntClick[ "Apply" ]; sntContents[ ]
        }
    ] ],
    { True, True, 0, True, 1, True, { "The last text", "The first text", "Newer text", _BoxData } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Replay"
]

(* If the user changed a cell of the waiting edits, the next turn has the user's version and can edit it. The model is
   told. What it doesn't edit again stays in the bar as left out. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { read },
        sntFix[ "c2", "first" -> "second" ];
        sntFix[ "c4", "last" -> "final" ];
        sntWrite[ "<cell id='c3' CellTags='x'/>" ];
        sntEndTurn[ ];
        sntUser[ "Type", 2, " by the user" ];
        sntUser[ "Type", 4, " by the user" ];
        read = snt[ "ReadCells" ];
        sntFix[ "c2", "first text by" -> "FIRST text by" ];
        sntEndTurn[ ];
        {
            StringMatchQ[ read, $sntWaiting ] && StringContainsQ[ read, "Your earlier edits of c2, c4 were left out" ],
            StringCases[ read, "\nThe " ~~ Except[ "\n" ].. ],
            sntBarText[ ],
            sntClick[ "Apply" ]; sntContents[ ]
        }
    ] ],
    {
        True,
        { "\nThe first text by the user", "\nThe last text by the user" },
        { "Cells: 2 changed, 0 added, 0 deleted. The notebook has not changed yet.", $sntLeftOut <> ": 1" },
        { "Title", "The FIRST text by the user", _BoxData, "The last text by the user" }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Replay-UserWins"
]

(* A turn that evaluates the same chat input again (Regenerate) starts from the edits as they were before that input, also if
   it doesn't use the tools. The input of another message leaves them alone. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { inputs, turn, pending },
        inputs  = Cells @ NotebookPut @ Notebook @ { Cell[ "one", "ChatInput" ], Cell[ "two", "ChatInput" ] };
        turn    = Function[ { n, edit }, Block[ { Wolfram`Chatbook`Common`$evaluationCell = inputs[[ n ]] }, Wolfram`Chatbook`Common`undoTurnEdits @ inputs[[ n ]]; edit; sntEndTurn[ ] ], HoldRest ];
        pending = StringDelete[ sntBarText[ ], " The notebook has not changed yet." ] &;
        {
            turn[ 1, sntFix[ "c2", "first" -> "second" ] ]; pending[ ],
            turn[ 2, sntWrite[ "<cell style='Text'>\nA\n</cell>" ] ]; pending[ ],
            turn[ 2, sntWrite[ "<cell style='Text'>\nB\n</cell>" ] ]; pending[ ],
            turn[ 2, Null ]; pending[ ],
            turn[ 2, sntWrite[ "<cell style='Text'>\nC\n</cell>" ] ]; sntClick[ "Apply" ]; sntContents[ ],
            turn[ 1, sntWrite[ "<cell id='c1' delete='true'/>" ] ]; turn[ 1, Null ]; pending[ ]
        }
    ] ],
    {
        { "Cells: 1 changed, 0 added, 0 deleted." },
        { "Cells: 1 changed, 1 added, 0 deleted." },
        { "Cells: 1 changed, 1 added, 0 deleted." },
        { "Cells: 1 changed, 0 added, 0 deleted." },
        { "Title", "The second text", _BoxData, "The last text", "C" },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Regenerate"
]

(* Another chat can read the notebook as it is, but not edit it before the user has decided, also if the proposal belongs
   to another kernel, which only the bar shows *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { edit, refusedQ },
        edit     = sntChat[ "chat2", sntWrite[ "<cell id='c4' delete='true'/>" ] ] &;
        refusedQ = StringContainsQ[ "has proposed edits of another chat that wait for the user's decision" ];
        sntWrite[ "<cell id='c1' delete='true'/>" ];
        sntEndTurn[ ];
        {
            refusedQ @ edit[ ],
            StringContainsQ[ sntChat[ "chat2", snt[ "ReadCells" ] ], "Title" ],
            Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`$pendingEdits = <| |> }, refusedQ @ edit[ ] ],
            sntClick[ "Apply" ]; sntContents[ ],
            refusedQ @ edit[ ]
        }
    ] ],
    { True, True, True, { "The first text", _BoxData, "The last text" }, False },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-OtherChat"
]

(* A notebook that the user closes takes its bar and its proposal with it, also if the file is opened again *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { edit },
        edit[ ] := (sntWrite[ "<cell id='c1' delete='true'/>" ]; sntEndTurn[ ]; Wolfram`Chatbook`Tools`NotebookTools`Private`$pendingEdits[[ All, "Notebook" ]]);
        {
            Values @ edit[ ] === { $snt },
            NotebookClose @ $snt;
            $sntListed[[ 1, "NotebookObject" ]] = $snt = NotebookPut @ Notebook @ $sntCells;
            StringStartsQ[ snt[ "ReadCells" ], "Notebook" ],
            Values @ edit[ ] === { $snt }
        }
    ] ],
    { True, False, True },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-ClosedNotebook"
]

(* The buttons of the bar evaluate in the kernel of the chat's cell, which has the proposal, and not in the notebook's.
   (The sidebar cell of a notebook has an evaluator of its own.) *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { chat },
        SetOptions[ $snt, Evaluator -> "NotebookKernel" ];
        chat = NotebookPut @ Notebook[ { Cell[ "chat", "Text" ] }, Evaluator -> "ChatKernel" ];
        sntWrite[ "<cell id='c1' delete='true'/>" ];
        Block[ { Wolfram`Chatbook`Common`$evaluationCell = First @ Cells @ chat }, sntEndTurn[ ] ];
        Union @ Cases[ NotebookRead @ sntBars[ ], ButtonBox[ __, Evaluator -> evaluator_, ___ ] :> evaluator, Infinity ]
    ] ],
    { "ChatKernel" },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Evaluator"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Files and New Notebooks*)

(* A file that is not open can be read, from a temporary copy that evaluates nothing and is deleted, but not edited. A
   new notebook is shown when the turn ends. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { file, opened, edited, copies, before },
        $sntEvaluated = 0;
        before    = FileNames[ "ChatbookNotebookCopy-*.nb", $TemporaryDirectory ];
        copies[ ] := Complement[ FileNames[ "ChatbookNotebookCopy-*.nb", $TemporaryDirectory ], before ];
        WithCleanup[
            file = Export[
                FileNameJoin @ { $TemporaryDirectory, "StagedNotebookEdits-" <> CreateUUID[ ] <> ".nb" },
                Notebook[
                    { Cell[ "In the file", "Text" ], Cell[ BoxData @ DynamicBox @ ToBoxes[ Global`$sntEvaluated++ ], "Output" ] },
                    NotebookDynamicExpression :> Dynamic[ Global`$sntEvaluated++ ]
                ],
                "NB"
            ],
            opened = snt[ "OpenNotebook", <| "notebook" -> file |> ];
            edited = sntWrite[ "<cell style='Text'>\nNo\n</cell>" ];
            {
                StringContainsQ[ opened, "In the file" ],
                StringContainsQ[ edited, " is not open. In this version of Wolfram only open notebooks can be edited" ],
                Length @ copies[ ],
                snt[ "CloseNotebook" ]; { copies[ ], FileExistsQ @ file, $sntEvaluated },
                snt[ "OpenNotebook" ]; sntWrite[ "<cell style='Text'>\nYes\n</cell>" ]; sntEndTurn[ ],
                First /@ NotebookRead @ Cells @ First @ Complement[ Notebooks[ ], $sntBefore, { $snt } ]
            },
            Quiet @ DeleteFile @ file
        ]
    ] ],
    { True, True, 1, { { }, True, 0 }, { 1, 1 }, { "Yes" } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-FilesAndNewNotebooks"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Review*)

(* The review window has the old and the new cell of a change, next to each other in the notebook's order, and a moved
   cell once. It is no notebook of the chat, has the buttons for the decision (that its Apply is one step of Undo can't be
   seen here), and goes when the user has decided. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { windows, buttons },
        windows[ ] := Complement[ Notebooks[ ], $sntBefore, { $snt } ];
        sntWrite[ "<cell id='c4' before='c1'/>\n<cell id='c3' delete='true'/>\n<cell style='Text' after='c1'>\nNew text\n</cell>" ];
        sntEndTurn[ ];
        sntClick[ "Review" ];
        {
            sntReview[ ],
            Length @ windows[ ],
            Wolfram`Chatbook`ChatModes`Common`includedNotebookQ /@ Prepend[ windows[ ], $snt ],
            buttons = sntButtons @ Cells[ First @ windows[ ], DockedCell -> True ];
            Cases[ buttons, "Discard" | "Apply" | "ReviewApply", Infinity ],
            ReleaseHold @ First @ buttons; windows[ ],
            sntBars[ ]
        }
    ] ],
    { { "Moved", "The last text", "Added", "New text", "Deleted", { __ } | _RowBox }, 1, { True, False }, { "Discard", "ReviewApply" }, { }, { } },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Review"
]

(* An output that an evaluation replaced is one changed cell for the user, in the bar and in the review, with the old one
   first. An output without a counterpart is a deleted or an added cell. *)
VerificationTest[
    sntWithNotebook[
        { Cell[ BoxData[ "x" ], "Input" ], Cell[ BoxData[ "1" ], "Output" ], Cell[ BoxData[ "2" ], "Output" ], Cell[ BoxData[ "y" ], "Input" ] },
        Block[
            {
                Wolfram`Chatbook`Common`$selectedTools  = <| "WolframLanguageEvaluator" -> True |>,
                Wolfram`Chatbook`Common`evaluateToCells = <| "Cells" -> { Cell[ BoxData[ #1 /. { "x" -> "3", "y" -> "4" } ], "Output" ] }, "Left" -> { } |> &
            },
            snt[ "WriteCells", <| "cells" -> "<cell id='c1'/>\n<cell id='c4'/>", "evaluate" -> True |> ];
            sntEndTurn[ ];
            { sntBarText[ ], sntReview[ ], sntClick[ "Apply" ]; sntContents[ ] }
        ]
    ],
    {
        { "Cells: 1 changed, 1 added, 1 deleted. The notebook has not changed yet." },
        { "Changed", "1", "3", "Deleted", "2", "Added", "4" },
        { BoxData[ "x" ], BoxData[ "3" ], BoxData[ "y" ], BoxData[ "4" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Review-Outputs"
]

(* The changed words of text and the changed tokens of code are marked, in each of the two cells those that the other one
   lacks. Cells without anything in common stay whole. *)
VerificationTest[
    Module[ { marked },
        marked[ a_, b_ ] := Replace[
            Wolfram`Chatbook`Tools`NotebookTools`Private`markedCells[ Cell[ a, "Text" ], Cell[ b, "Text" ] ],
            StyleBox[ part_, Background -> _ ] :> "*" <> ToString @ part <> "*",
            Infinity
        ];
        {
            marked[ "One red word.", "One green word." ],
            marked[ TextData @ { "See ", ButtonBox[ "x" ], " and y" }, "See and y" ],
            marked[
                BoxData @ RowBox @ { "f", "[", RowBox @ { "x", ",", "1" }, "]" },
                BoxData @ { RowBox @ { "f", "[", RowBox @ { "x", ",", "2" }, "]" }, "\n", "y" }
            ],
            marked[ "One", "Two" ],
            marked[ "One", BoxData[ "One" ] ]
        }
    ],
    {
        { Cell[ TextData @ { "One ", "*red *", "word." }, "Text" ], Cell[ TextData @ { "One ", "*green *", "word." }, "Text" ] },
        { Cell[ TextData @ { "See ", "*ButtonBox[x]*", "* *", "and ", "y" }, "Text" ], Cell[ TextData @ { "See ", "and ", "y" }, "Text" ] },
        {
            Cell[ BoxData @ RowBox @ { "f", "[", "x", ",", "*1*", "]" }, "Text" ],
            Cell[ BoxData @ RowBox @ { "f", "[", "x", ",", "*2*", "]", "*\n*", "*y*" }, "Text" ]
        },
        { Cell[ "One", "Text" ], Cell[ "Two", "Text" ] },
        { Cell[ "One", "Text" ], Cell[ BoxData[ "One" ], "Text" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-MarkedWords"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Wording*)

(* The result of each call that edits an open notebook says that the edits wait, also after the user applied earlier ones.
   What is said of those does not read as if it were about the new ones. *)
VerificationTest[
    sntWithNotebook[ $sntCode, sntEvaluating @ Module[ { results, waits },
        waits = StringContainsQ[ "The notebook has not changed yet: say so in your reply. With your edits:\n\n" ];
        results = {
            sntFix[ "c1", "x" -> "X" ],
            sntEndTurn[ ]; sntClick[ "Apply" ];
            sntWrite[ "<cell style='Text'>\nNew\n</cell>" ],
            snt[ "WriteCells", <| "cells" -> "<cell id='c3'/>", "evaluate" -> True |> ]
        };
        {
            results,
            waits /@ results,
            waits @ snt[ "ReadCells" ]
        }
    ] ],
    {
        {
            _String? (StringStartsQ[ "Proposed to the user" ~~ __ ~~ "\n\nEdited c1 of abcdef11. It now reads:\n" ]),
            _String? (StringStartsQ[ "Notebook abcdef11: The user applied the edits of your earlier turn. New edits wait for the user again.\n\nProposed to the user" ]),
            _String? (StringEndsQ[ "With your edits:\n\nEvaluated c3" ~~ __ ])
        },
        { True, True, True },
        False
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Results"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Approval*)

(* If the edits are approved ("AutoApplyNotebookEdits"), here for the session, the result says that they are applied
   after the turn, and the end of the turn presses the bar's Apply (pressButton). The click is evaluated when the turn
   has ended, which sntClick stands for here, and the model is told that the edits were applied. Without approval
   nothing is pressed.
   A turn gives the result of its edit, the numbers of hidden copies, and the buttons that were pressed, by the cell's
   content: the bar's. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { turn, approved, applied, asked },
        turn = Function[ approve, Module[ { pressed = { }, result, copies },
            Wolfram`Chatbook`ChatbookAction[ "AutoApplyNotebookEdits", $snt, approve ];
            Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`pressButton = AppendTo[ pressed, { ## } ] & },
                result = sntFix[ "c2", If[ approve === "Session", "first" -> "second", "second" -> "third" ] ];
                copies = sntEndTurn[ ]
            ];
            { result, copies, Replace[ pressed, { nb_, cell_, id_ } :> { nb === $snt, NotebookRead @ cell === NotebookRead @ First @ sntBars[ ], id }, { 1 } ] }
        ] ];
        approved = turn[ "Session" ];
        sntClick[ "Apply" ];
        applied = { sntContents[ ], snt[ "ReadCells" ], sntBars[ ] };
        asked = turn[ "Ask" ];
        {
            StringStartsQ[ approved[[ 1 ]], "The user lets your edits of this notebook be applied without review" ],
            Rest @ approved,
            applied[[ 1 ]],
            StringStartsQ[ applied[[ 2 ]], "Notebook abcdef11: The edits of your earlier turn were applied." ],
            applied[[ 3 ]],
            StringStartsQ[ asked[[ 1 ]], "Proposed to the user" ],
            Rest @ asked,
            Length @ sntBars[ ]
        }
    ] ],
    {
        True, { { 1, 0 }, { { True, True, "NotebookEditsApply" } } },
        { "Title", "The second text", _, "The last text" }, True, { },
        True, { { 1, 0 }, { } }, 1
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-Approved"
]

(* What the user changes during the turn counts, also if it isn't changed with CurrentChatSettings, which empties the
   chat's cache of settings: the checkbox in the notebook's Advanced Settings. After Stop, the edits wait. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Wolfram`Chatbook`Common`withChatState @ Module[ { approve, approvedQ },
        approve   = (CurrentValue[ $snt, { TaggingRules, "ChatNotebookSettings", "AutoApplyNotebookEdits" } ] = #) &;
        approvedQ = Wolfram`Chatbook`Tools`NotebookTools`Private`autoApplyEditsQ;
        {
            approvedQ @ $snt,
            approve @ True; approvedQ @ $snt,
            approve @ Inherited; approvedQ @ $snt,
            approve @ True; Block[ { Wolfram`Chatbook`Common`$chatStopRequested = True }, approvedQ @ $snt ]
        }
    ] ],
    { False, True, False, False },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-ApprovalDuringTurn"
]

(* The bar's menu starts at the scope that approves the notebook's edits, if one does. A choice resets the setting for
   the notebook, the session and $FrontEnd, and sets it for the scope chosen, so that it is what the menu says whatever
   another menu set, and its label shows the choice. sntWithNotebook restores the values of $FrontEnd and the session,
   which outlast the test. *)
VerificationTest[
    sntWithNotebook[ $sntCells, Module[ { key, setting, choose, menu },
        key     = { TaggingRules, "ChatNotebookSettings", "AutoApplyNotebookEdits" };
        setting = { CurrentValue[ $snt, key ], CurrentValue[ $FrontEndSession, key ], CurrentValue[ $FrontEnd, key ] } &;
        choose  = Wolfram`Chatbook`ChatbookAction[ "AutoApplyNotebookEdits", $snt, # ] &;
        (* the text that the menu's label starts with, and the text and choice of each item, with whether the item
           sets the menu's own variable, which the label shows, to its text *)
        menu    = Function[
            sntFix[ "c2", "first" -> "second" ];
            Block[ { Wolfram`Chatbook`Tools`NotebookTools`Private`pressButton = Null & }, sntEndTurn[ ] ];
            WithCleanup[
                Cases[
                    NotebookRead @ sntBars[ ],
                    DynamicModuleBox[ { Verbatim[ Set ][ var_Symbol, start_String ] }, body_, ___ ] :> {
                        start,
                        Cases[
                            body,
                            HoldPattern[ key_String :> CompoundExpression[ ___, _[ "AutoApplyNotebookEdits", _, choice_String ], Verbatim[ Set ][ v_Symbol, shown_String ] ] ] :>
                                { ToExpression @ key, choice, HoldComplete @ v === HoldComplete @ var && ToExpression @ key === shown },
                            Infinity
                        ]
                    },
                    Infinity
                ],
                sntClick[ "Discard" ]
            ]
        ];
        {
            menu[ ],
            choose[ "Session" ]; setting[ ],
            CurrentValue[ $snt, key ] = True; menu[ ],
            choose[ "Always" ]; setting[ ],
            choose[ "Ask" ]; setting[ ]
        }
    ] ],
    {
        { { "Always ask", { { "Always ask", "Ask", True }, { "Don't ask again", "Always", True }, { "Don't ask again this session", "Session", True }, { "Don't ask again for this notebook", "Notebook", True } } } },
        { Inherited, True, Inherited },
        { { "Don't ask again for this notebook", { { "Always ask", "Ask", True }, { "Don't ask again", "Always", True }, { "Don't ask again this session", "Session", True }, { "Don't ask again for this notebook", "Notebook", True } } } },
        { Inherited, Inherited, True },
        { Inherited, Inherited, Inherited }
    },
    SameTest -> MatchQ,
    TestID   -> "StagedNotebookEdits-ApprovalMenu"
]

(* :!CodeAnalysis::EndBlock:: *)
