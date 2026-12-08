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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Calls the NotebookReader tool function as it would be called in a Notebook Assistant window chat that is focused on
   nb, with the given settings and tool parameters: *)
VerificationTest[
    workspaceNotebookReader // ClearAll;
    workspaceNotebookReader[ nb_NotebookObject, settings_Association, params_Association ] :=
        Block[
            {
                Wolfram`Chatbook`$WorkspaceChat   = True,
                Wolfram`Chatbook`$SidebarChat     = False,
                Wolfram`Chatbook`$ChatHandlerData = <|
                    "ChatNotebookSettings" -> <|
                        AbsoluteCurrentChatSettings @ nb,
                        "AllowSelectionContext" -> True,
                        "FocusedNotebook"       -> nb,
                        settings
                    |>
                |>
            },
            Wolfram`Chatbook`Tools`Private`notebookReader @ params
        ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "WorkspaceNotebookReader-Definition"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Selection Scope*)

(* The default scope gives the same view as the automatic notebook context: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$contextPrompt   = "chat context",
            Wolfram`Chatbook`Common`$selectionPrompt = "chat selection",
            Wolfram`Chatbook`Common`$contextImages   = { "chat images" }
        },
        UsingFrontEnd @ Module[ { nb, cells, result, chatState, expected },
            WithCleanup[
                nb = CreateDocument @ {
                    Cell[ "Reader Test", "Title" ],
                    Cell[ "BEFORE-111 text before the selection", "Text" ],
                    Cell[ "SELECTED-222", "Text" ],
                    Cell[ "AFTER-333 text after the selection", "Text" ]
                };
                cells = Cells @ nb;
                SelectionMove[ cells[[ 3 ]], All, Cell ];
                result = workspaceNotebookReader[ nb, <| |>, <| |> ];
                (* The chat's own notebook context should be unchanged by the tool: *)
                chatState = {
                    Wolfram`Chatbook`Common`$contextPrompt,
                    Wolfram`Chatbook`Common`$selectionPrompt,
                    Wolfram`Chatbook`Common`$contextImages
                };
                expected = Wolfram`Chatbook`ChatModes`Common`getContextFromSelection[
                    None,
                    nb,
                    <| AbsoluteCurrentChatSettings @ nb, "AllowSelectionContext" -> True |>
                ];
                {
                    result === expected,
                    StringContainsQ[ result, "<notebook>" ~~ __ ~~ "<metadata>" ~~ __ ~~ "</notebook>" ],
                    StringContainsQ[ result, "BEFORE-111" ~~ __ ~~ "<selection>" ~~ __ ~~ "SELECTED-222" ],
                    StringContainsQ[ result, "SELECTED-222" ~~ __ ~~ "</selection>" ~~ __ ~~ "AFTER-333" ],
                    chatState
                },
                NotebookClose @ nb
            ]
        ]
    ],
    { True, True, True, True, { "chat context", "chat selection", { "chat images" } } },
    SameTest -> MatchQ,
    TestID   -> "SelectionScope-Workspace"
]

(* Tool results stay in the conversation, so they should not include relative times that go stale: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, result },
        WithCleanup[
            nb = CreateDocument @ { Cell[ "Some text", "Text" ] };
            SelectionMove[ nb, After, Notebook ];
            NotebookWrite[ nb, Cell[ "MODIFIED-444", "Text" ] ];
            result = workspaceNotebookReader[ nb, <| |>, <| |> ];
            {
                StringContainsQ[ result, "MODIFIED-444" ],
                StringContainsQ[ result, "MemoryModificationTime: " ],
                StringFreeQ[ result, "MemoryModificationTime: " ~~ Except[ "\n" ]... ~~ "(" ]
            },
            NotebookClose @ nb
        ]
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "SelectionScope-NoRelativeTimes"
]

(* In the sidebar, the notebook is the one that contains the sidebar: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, cells, sidebarCell, result },
        WithCleanup[
            nb = CreateDocument @ {
                Cell[ "SIDEBAR-NB-555", "Text" ],
                Cell[ "SIDEBAR-NB-666", "Text" ],
                Cell[ "sidebar", "Text" ]
            };
            cells = Cells @ nb;
            sidebarCell = Last @ cells;
            Internal`InheritedBlock[ { Wolfram`Chatbook`ChatModes`Common`sidebarCellObject },
                Wolfram`Chatbook`ChatModes`Common`sidebarCellObject[ _NotebookObject ] := sidebarCell;
                Block[
                    {
                        Wolfram`Chatbook`$WorkspaceChat                  = False,
                        Wolfram`Chatbook`$SidebarChat                    = True,
                        Wolfram`Chatbook`Common`$chatState               = True,
                        Wolfram`Chatbook`Common`$evaluationNotebook      = nb,
                        Wolfram`Chatbook`Common`$sidebarSelectionContext = None,
                        Wolfram`Chatbook`$ChatHandlerData                = <|
                            "ChatNotebookSettings" -> <|
                                AbsoluteCurrentChatSettings @ nb,
                                "AllowSelectionContext" -> True
                            |>
                        |>
                    },
                    result = Wolfram`Chatbook`Tools`Private`notebookReader @ <| |>
                ]
            ];
            {
                StringContainsQ[ result, "<notebook>" ],
                StringContainsQ[ result, "SIDEBAR-NB-555" ~~ __ ~~ "SIDEBAR-NB-666" ]
            },
            NotebookClose @ nb
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "SelectionScope-Sidebar"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*All Scope*)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, page1, page2, tooFar },
        WithCleanup[
            nb = CreateDocument @ {
                Cell[ "CELL-1", "Text" ],
                Cell[ "CELL-2", "Text" ],
                Cell[ "EXCLUDED-CELL", { "Text", "ChatExcluded" } ],
                Cell[ "CELL-3", "Text" ],
                Cell[ "CELL-4", "Text" ],
                Cell[ "CELL-5", "Text" ]
            };
            SelectionMove[ First @ Cells @ nb, All, Cell ];
            Block[ { Wolfram`Chatbook`ChatModes`Context`Private`$notebookReaderPageSize = 3 },
                page1  = workspaceNotebookReader[ nb, <| |>, <| "scope" -> "all" |> ];
                page2  = workspaceNotebookReader[ nb, <| |>, <| "scope" -> "all", "offset" -> 4 |> ];
                tooFar = workspaceNotebookReader[ nb, <| |>, <| "scope" -> "all", "offset" -> 6 |> ]
            ];
            {
                StringContainsQ[ page1, "cells 1 to 3 of 5" ],
                StringContainsQ[ page1, "<metadata>" ~~ __ ~~ "CELL-1" ~~ __ ~~ "CELL-2" ~~ __ ~~ "CELL-3" ],
                StringFreeQ[ page1, "CELL-4" | "EXCLUDED-CELL" | "<selection>" ],
                StringContainsQ[ page1, "offset 4" ],
                StringContainsQ[ page2, "cells 4 to 5 of 5" ],
                StringContainsQ[ page2, "CELL-4" ~~ __ ~~ "CELL-5" ],
                StringFreeQ[ page2, "CELL-3" ],
                StringContainsQ[ page2, "end of the notebook" ],
                StringContainsQ[ tooFar, "has 5 cells" ]
            },
            NotebookClose @ nb
        ]
    ],
    { True, True, True, True, True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "AllScope-Paging"
]

(* The result doesn't depend on how much of the chat's token budget is left, and doesn't use it up: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, settings, read, outside, inside },
        WithCleanup[
            nb = CreateDocument @ Table[
                Cell[ "CELL-" <> ToString @ i <> ": " <> StringRepeat[ "lorem ipsum dolor sit amet ", 10 ], "Text" ],
                { i, 6 }
            ];
            SelectionMove[ Cells[ nb ][[ 3 ]], All, Cell ];
            (* In a chat, the settings are already resolved when the tool is called: *)
            settings = <| AbsoluteCurrentChatSettings @ nb, "AllowSelectionContext" -> True, "FocusedNotebook" -> nb |>;
            read = Block[
                {
                    Wolfram`Chatbook`$WorkspaceChat   = True,
                    Wolfram`Chatbook`$SidebarChat     = False,
                    Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> settings |>
                },
                Wolfram`Chatbook`Tools`Private`notebookReader @ <| |>
            ] &;
            outside = read[ ];
            inside = Block[
                {
                    Wolfram`Chatbook`Common`$chatState               = True,
                    Wolfram`Chatbook`Common`$tokenBudget             = 100,
                    Wolfram`Chatbook`Common`$tokenPressure           = 0.99,
                    Wolfram`Chatbook`Common`$initialCellStringBudget = 1000,
                    Wolfram`Chatbook`Common`$cellStringBudget        = 0
                },
                { read[ ], Wolfram`Chatbook`Common`$tokenBudget, Wolfram`Chatbook`Common`$cellStringBudget }
            ];
            { StringContainsQ[ outside, "CELL-3:" ], inside === { outside, 100, 0 } },
            NotebookClose @ nb
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "IndependentOfChatTokenBudget"
]

(* When a page does not fit in the token budget, it ends early instead of silently skipping cells at its start: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, page, last, shown, next },
        WithCleanup[
            nb = CreateDocument @ Table[
                Cell[ "CELL-" <> ToString @ i <> ": " <> StringRepeat[ "lorem ipsum dolor sit amet ", 40 ], "Text" ],
                { i, 12 }
            ];
            page = workspaceNotebookReader[ nb, <| "MaxContextTokens" -> 8000 |>, <| "scope" -> "all" |> ];
            last = First[ StringCases[ page, "cells 1 to " ~~ n: DigitCharacter.. ~~ " of 12" :> FromDigits @ n ], 0 ];
            shown = Select[ Range @ 12, StringContainsQ[ page, "CELL-" <> ToString @ # <> ":" ] & ];
            next = workspaceNotebookReader[
                nb,
                <| "MaxContextTokens" -> 8000 |>,
                <| "scope" -> "all", "offset" -> last + 1 |>
            ];
            {
                1 < last < 12,
                shown === Range @ last,
                StringContainsQ[ page, "offset " <> ToString[ last + 1 ] ],
                StringContainsQ[ next, "cells " <> ToString[ last + 1 ] <> " to " ],
                StringContainsQ[ next, "CELL-" <> ToString[ last + 1 ] <> ":" ]
            },
            NotebookClose @ nb
        ]
    ],
    { True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "AllScope-TokenBudget"
]

(* Invalid parameters fall back to the defaults: *)
VerificationTest[
    {
        Wolfram`Chatbook`Tools`Private`notebookReaderScope /@ { "all", " All ", "selection", "other", "", Missing[ ] },
        Wolfram`Chatbook`Tools`Private`notebookReaderOffset /@ { 3, 0, -1, "", Missing[ ] }
    },
    {
        { "all", "all", "selection", "selection", "selection", "selection" },
        { 3, 1, 1, 1, 1 }
    },
    SameTest -> MatchQ,
    TestID   -> "Parameters-Defaults"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Calls*)

(* A call with no arguments gives the default scope with the Simple tool method, which the Notebook Assistant uses by
   default. A text call ("/nb_read" before "/exec") and a native call with no arguments (converted to "\n/nb_read\n")
   both give an empty argument string: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, tool, call, textCall, nativeCall, expected },
        WithCleanup[
            nb = CreateDocument @ { Cell[ "Some text", "Text" ], Cell[ "NO-ARGUMENTS-888", "Text" ] };
            SelectionMove[ Last @ Cells @ nb, All, Cell ];
            tool = Wolfram`Chatbook`$DefaultTools[ "NotebookReader" ];
            call = Function[
                Block[
                    {
                        Wolfram`Chatbook`Common`$selectedTools = <| "NotebookReader" -> tool |>,
                        Wolfram`Chatbook`$WorkspaceChat        = True,
                        Wolfram`Chatbook`$SidebarChat          = False,
                        Wolfram`Chatbook`$ChatHandlerData      = <|
                            "ChatNotebookSettings" -> <|
                                AbsoluteCurrentChatSettings @ nb,
                                "AllowSelectionContext" -> True,
                                "FocusedNotebook"       -> nb
                            |>
                        |>
                    },
                    GenerateLLMToolResponse[
                        LLMConfiguration @ <| "Tools" -> { tool } |>,
                        Last @ Wolfram`Chatbook`Common`simpleToolRequestParser[ # ]
                    ][ "Output" ]
                ]
            ];
            textCall   = call[ "Let me look at your notebook.\n/nb_read" ];
            nativeCall = call[ "\n/nb_read\n" ];
            expected   = workspaceNotebookReader[ nb, <| |>, <| |> ];
            {
                textCall === expected,
                nativeCall === expected,
                StringContainsQ[ expected, "<selection>" ~~ __ ~~ "NO-ARGUMENTS-888" ]
            },
            NotebookClose @ nb
        ]
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "SimpleToolMethod-NoArguments"
]

(* NotebookReader results don't get the notice that the user does not see the tool output, since their images come
   from the user's own notebook. Other tools still get it: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$openToolCallBoxes = Automatic,
            Wolfram`Chatbook`Common`$selectedTools     = KeyTake[
                Wolfram`Chatbook`$DefaultTools,
                { "NotebookReader", "WolframLanguageEvaluator" }
            ]
        },
        Wolfram`Chatbook`SendChat`Private`checkToolMarkdownOutput[
            Last @ Wolfram`Chatbook`Common`simpleToolRequestParser[ # ],
            "![Image](attachment://content-abc12)"
        ] & /@ { "/nb_read\nall", "/wl\nPlot[x, {x, 0, 1}]" }
    ],
    { "![Image](attachment://content-abc12)", _String? (StringContainsQ[ "The user does not see the output" ]) },
    SameTest -> MatchQ,
    TestID   -> "ToolResponse-NoMarkdownImageNotice"
]

(* A chat with the notebook tools reads the user's selection with ReadCells (cells "selection") instead, whose results
   don't get the notice either, for a text call and a native one. Other ReadCells calls can read any notebook, so they
   still get it: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$openToolCallBoxes = Automatic,
            Wolfram`Chatbook`Common`$selectedTools     = KeyTake[
                Wolfram`Chatbook`$DefaultTools,
                { "ReadCells", "WolframLanguageEvaluator" }
            ]
        },
        Wolfram`Chatbook`SendChat`Private`checkToolMarkdownOutput[ #, "![Image](attachment://content-abc12)" ] & /@ {
            Last @ Wolfram`Chatbook`Common`simpleToolRequestParser[ "/nb_cells\nselection" ],
            LLMToolRequest[ "read_cells", <| "cells" -> " Selection ", "full" -> True |>, "call" ],
            Last @ Wolfram`Chatbook`Common`simpleToolRequestParser[ "/nb_cells\nc1-c3" ],
            Last @ Wolfram`Chatbook`Common`simpleToolRequestParser[ "/nb_cells" ],
            LLMToolRequest[ "read_cells", <| "notebook" -> "selection" |>, "call" ]
        }
    ],
    {
        "![Image](attachment://content-abc12)",
        "![Image](attachment://content-abc12)",
        _String? (StringContainsQ[ "The user does not see the output" ]),
        _String? (StringContainsQ[ "The user does not see the output" ]),
        _String? (StringContainsQ[ "The user does not see the output" ])
    },
    SameTest -> MatchQ,
    TestID   -> "ToolResponse-NoMarkdownImageNotice-ReadCells"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Unavailable Notebooks*)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$WorkspaceChat             = False,
            Wolfram`Chatbook`$SidebarChat               = True,
            Wolfram`Chatbook`Common`$evaluationNotebook = None,
            Wolfram`Chatbook`$ChatHandlerData           = <|
                "ChatNotebookSettings" -> <| "AllowSelectionContext" -> True |>
            |>
        },
        Wolfram`Chatbook`Tools`Private`notebookReader @ <| |>
    ],
    _String? (StringContainsQ[ "no notebook to read" ]),
    SameTest -> MatchQ,
    TestID   -> "NoNotebook"
]

VerificationTest[
    UsingFrontEnd @ Module[ { nb, result },
        WithCleanup[
            nb = CreateDocument @ { Cell[ "HIDDEN-777", "Text" ] };
            result = workspaceNotebookReader[ nb, <| "AllowSelectionContext" -> False |>, <| "scope" -> "all" |> ];
            { StringFreeQ[ result, "HIDDEN-777" ], StringContainsQ[ result, "turned off notebook content" ] },
            NotebookClose @ nb
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "SelectionContextDisabled"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cell Syntax*)

(* Evaluates eval for calls of the NotebookReader tool function (readerResult), as workspaceNotebookReader makes them,
   and of the ReadCells tool (cellsResult), in a chat that has the tools $readerTools. A chat with the notebook tools
   has ReadCells and not NotebookReader (see selectTools). NotebookReader stays in a chat whose own "Tools" setting
   names it with other notebook tools but not ReadCells ($readerToolsWithReader): there it gives the cell syntax too.
   The tools are selected after the settings are resolved, which selects tools itself. The selected tools, the tools'
   state and the stores that reading writes to are Blocked, so that nothing is left for other tests. *)
VerificationTest[
    toolsNotebookReader // ClearAll;
    toolsNotebookReader // Attributes = { HoldRest };
    toolsNotebookReader[ nb_NotebookObject, eval_ ] := Block[
        {
            Wolfram`Chatbook`Tools`NotebookTools`Private`$cellTables = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots  = <| |>,
            Wolfram`Chatbook`Tools`NotebookTools`Private`$shownDiffs = <| |>,
            Wolfram`Chatbook`Common`$attachments                     = <| |>,
            Wolfram`Chatbook`Common`$notebookAttachments             = <| |>,
            Wolfram`Chatbook`Common`$selectedTools                   = <| |>,
            Wolfram`Chatbook`$WorkspaceChat                          = True,
            Wolfram`Chatbook`$SidebarChat                            = False,
            $readerSettings,
            $readerTools                                             = { "ReadCells" }
        },
        $readerSettings = <| AbsoluteCurrentChatSettings @ nb, "AllowSelectionContext" -> True, "FocusedNotebook" -> nb |>;
        eval
    ];
    $readerToolsWithReader = { "NotebookReader", "EditInCell" };
    readerChat // ClearAll;
    readerChat // Attributes = { HoldFirst };
    readerChat[ eval_ ] := Block[
        {
            Wolfram`Chatbook`Common`$selectedTools = KeyTake[ Wolfram`Chatbook`$DefaultTools, $readerTools ],
            Wolfram`Chatbook`$ChatHandlerData      = <| "ChatNotebookSettings" -> $readerSettings |>
        },
        eval
    ];
    readerResult[ params_Association ] := readerChat[ Wolfram`Chatbook`Tools`Private`notebookReader @ params ];
    cellsResult[ params_Association ] := readerChat @ Replace[
        Wolfram`Chatbook`$DefaultTools[ "ReadCells" ][ params ],
        KeyValuePattern[ "String" -> text_String ] :> text
    ];
    readerCellIDs[ result_String ] := StringCases[ result, "<cell id='" ~~ id: WordCharacter.. ~~ "'" :> id ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "CellSyntax-Definitions"
]

(* In a chat that has the notebook tools, ReadCells with cells "selection" gives the cells around the selection in the
   cell syntax (docs/cell-syntax.md), with the cell ids of those tools: the ids that ReadCells has for the same cells.
   A cell that is excluded from chats has an id and is not shown. It is what NotebookReader gives by default in a chat
   that has it with other notebook tools, whose pages of scope "all" are in the cell syntax too and count the cells
   that are shown. Without the tools NotebookReader gives markdown as before. *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, selection, all, reader, page1, page2 },
        WithCleanup[
            nb = CreateDocument @ {
                Cell[ "CELL-1", "Text" ],
                Cell[ "CELL-2", "Text" ],
                Cell[ "EXCLUDED-CELL", { "Text", "ChatExcluded" } ],
                Cell[ BoxData @ RowBox @ { "x", "=", FractionBox[ "1", "2" ] }, "Input" ],
                Cell[ "CELL-5", "Text" ]
            };
            SelectionMove[ Cells[ nb ][[ 2 ]], All, Cell ];
            toolsNotebookReader[
                nb,
                Block[ { Wolfram`Chatbook`ChatModes`Context`Private`$notebookReaderPageSize = 2 },
                    selection = cellsResult @ <| "cells" -> "selection" |>;
                    all       = cellsResult @ <| |>;
                    Block[ { $readerTools = $readerToolsWithReader },
                        reader = readerResult @ <| |>;
                        page1  = readerResult @ <| "scope" -> "all" |>;
                        page2  = readerResult @ <| "scope" -> "all", "offset" -> 3 |>
                    ];
                    {
                        readerCellIDs @ selection,
                        StringContainsQ[ selection, "<selection>\n\n<cell id='c2' style='Text'>\nCELL-2\n</cell>\n\n</selection>" ],
                        { readerCellIDs @ all, StringEndsQ[ all, "[1 cell that the user excluded from AI chats is left out.]" ] },
                        reader === selection,
                        { readerCellIDs @ page1, StringContainsQ[ page1, "cells 1 to 2 of 4" ], StringContainsQ[ page1, "offset 3" ] },
                        { readerCellIDs @ page2, StringContainsQ[ page2, "cells 3 to 4 of 4" ] },
                        StringContainsQ[ page2, "<cell id='c4' style='Input'>\nx = <RawBoxes>FractionBox[\"1\", \"2\"]</RawBoxes>\n</cell>" ],
                        StringFreeQ[ selection <> all <> page1 <> page2, "EXCLUDED-CELL" | "```" ],
                        Block[ { $readerTools = { "NotebookReader" } },
                            With[ { markdown = readerResult @ <| |> },
                                { readerCellIDs @ markdown, StringContainsQ[ markdown, "```wl\nx = (1/2)\n```" ] }
                            ]
                        ]
                    }
                ]
            ],
            NotebookClose @ nb
        ]
    ],
    {
        { "c1", "c2", "c4", "c5" },
        True,
        { { "c1", "c2", "c4", "c5" }, True },
        True,
        { { "c1", "c2" }, True, True },
        { { "c4", "c5" }, True },
        True,
        True,
        { { }, True }
    },
    SameTest -> MatchQ,
    TestID   -> "CellSyntax-SharedCellIDs"
]

(* A page of NotebookReader in the cell syntax that does not fit in the token budget ends early as well, and the next
   page starts with the cell after it: *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, page, last, next },
        WithCleanup[
            nb = CreateDocument @ Table[
                Cell[ "CELL-" <> ToString @ i <> ": " <> StringRepeat[ "lorem ipsum dolor sit amet ", 40 ], "Text" ],
                { i, 12 }
            ];
            toolsNotebookReader[
                nb,
                Block[ { $readerSettings = <| $readerSettings, "MaxContextTokens" -> 8000 |>, $readerTools = $readerToolsWithReader },
                    page = readerResult @ <| "scope" -> "all" |>;
                    last = First[ StringCases[ page, "cells 1 to " ~~ n: DigitCharacter.. ~~ " of 12" :> FromDigits @ n ], 0 ];
                    next = readerResult @ <| "scope" -> "all", "offset" -> last + 1 |>;
                    {
                        1 < last < 12,
                        readerCellIDs @ page === Table[ "c" <> ToString @ i, { i, last } ],
                        StringContainsQ[ page, "offset " <> ToString[ last + 1 ] ],
                        First[ readerCellIDs @ next, None ] === "c" <> ToString[ last + 1 ]
                    }
                ]
            ],
            NotebookClose @ nb
        ]
    ],
    { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "CellSyntax-AllScope-TokenBudget"
]

(* :!CodeAnalysis::EndBlock:: *)
