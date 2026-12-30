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

(* Evaluates eval with the front end calls made by the hover action replaced by stubs, and returns the result together
   with the list of front end lookups that were made. The "Inherited" values are what AbsoluteCurrentValue gives for
   ChatNotebookSettings keys, "TaggingRules" are the cell's own tagging rules, and "Settings" is what the full
   CurrentChatSettings resolution gives. *)
VerificationTest[
    SetAttributes[ hoverTestStubs, HoldRest ];
    hoverTestStubs[ config_Association, eval_ ] :=
        Module[ { inherited, rules, settings, tags, calls, result },
            inherited = Lookup[ config, "Inherited"   , <| |> ];
            rules     = Lookup[ config, "TaggingRules", <| |> ];
            settings  = Lookup[ config, "Settings"    , <| |> ];
            tags      = Lookup[ config, "CellTags"    , { } ];
            calls     = { };
            result    = Block[
                {
                    AbsoluteCurrentValue = Function[
                        AppendTo[ calls, { "ACV", #2 } ];
                        Replace[
                            #2,
                            {
                                { TaggingRules, "ChatNotebookSettings", key_ } :> Lookup[ inherited, key, Inherited ],
                                Magnification -> 1.0,
                                _ -> Inherited
                            }
                        ]
                    ],
                    CurrentValue = Function[
                        AppendTo[ calls, { "CV", #2 } ];
                        Replace[ #2, { { TaggingRules, key_ } :> Lookup[ rules, key, Inherited ], _ -> Inherited } ]
                    ],
                    Wolfram`Chatbook`CurrentChatSettings = Function[ AppendTo[ calls, "CurrentChatSettings" ]; settings ],
                    Wolfram`Chatbook`Common`topParentCell = Identity,
                    Wolfram`Chatbook`Common`cellTaggedQ = Function[ MemberQ[ tags, #2 ] ],
                    Cells = Function[ AppendTo[ calls, "Cells" ]; { } ],
                    NotebookDelete = Function[ AppendTo[ calls, "NotebookDelete" ]; Null ],
                    AttachCell = Function[ AppendTo[ calls, { "AttachCell", { ## } } ]; CellObject[ "attached" ] ]
                },
                eval
            ];
            { result, calls }
        ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "HoverTestStubs-Definition"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*workspaceOrSidebarChatQ*)

(* In the notebook assistant window, WorkspaceChat is inherited from the notebook, so one lookup is enough: *)
VerificationTest[
    hoverTestStubs[
        <| "Inherited" -> <| "WorkspaceChat" -> True |> |>,
        Wolfram`Chatbook`ChatModes`UI`Private`workspaceOrSidebarChatQ @ CellObject[ "test" ]
    ],
    { True, { { "ACV", { TaggingRules, "ChatNotebookSettings", "WorkspaceChat" } } } },
    SameTest -> MatchQ,
    TestID   -> "WorkspaceOrSidebarChatQ-Workspace"
]

VerificationTest[
    hoverTestStubs[
        <| "Inherited" -> <| "SidebarChat" -> True |> |>,
        Wolfram`Chatbook`ChatModes`UI`Private`workspaceOrSidebarChatQ @ CellObject[ "test" ]
    ],
    {
        True,
        {
            { "ACV", { TaggingRules, "ChatNotebookSettings", "WorkspaceChat" } },
            { "ACV", { TaggingRules, "ChatNotebookSettings", "SidebarChat" } }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "WorkspaceOrSidebarChatQ-Sidebar"
]

(* Regular chat notebooks fall back to resolving the full settings: *)
VerificationTest[
    hoverTestStubs[
        <| "Inherited" -> <| |>, "Settings" -> <| "WorkspaceChat" -> False |> |>,
        Wolfram`Chatbook`ChatModes`UI`Private`workspaceOrSidebarChatQ @ CellObject[ "test" ]
    ],
    { False, { { "ACV", _ }, { "ACV", _ }, "CurrentChatSettings" } },
    SameTest -> MatchQ,
    TestID   -> "WorkspaceOrSidebarChatQ-ChatNotebook"
]

(* A value that is not inherited (e.g. from a chat delimiter) is still found by the full settings resolution: *)
VerificationTest[
    hoverTestStubs[
        <| "Inherited" -> <| "WorkspaceChat" -> Inherited |>, "Settings" -> <| "SidebarChat" -> True |> |>,
        Wolfram`Chatbook`ChatModes`UI`Private`workspaceOrSidebarChatQ @ CellObject[ "test" ]
    ],
    { True, { { "ACV", _ }, { "ACV", _ }, "CurrentChatSettings" } },
    SameTest -> MatchQ,
    TestID   -> "WorkspaceOrSidebarChatQ-Fallback"
]

(* The result is the same as the full settings resolution that was used before, for every combination of values where
   an inherited True value is also True in the full settings (the full settings only differ from the inherited value if
   a chat delimiter overrides it): *)
VerificationTest[
    Module[ { values, configs },
        values  = { True, False, Inherited, $Failed };
        configs = Select[
            Flatten[
                Table[
                    <|
                        "Inherited" -> <| "WorkspaceChat" -> ws, "SidebarChat" -> sb |>,
                        "Settings"  -> DeleteCases[ <| "WorkspaceChat" -> fws, "SidebarChat" -> fsb |>, Missing ]
                    |>,
                    { ws, values }, { sb, values }, { fws, { True, False, Missing } }, { fsb, { True, False, Missing } }
                ],
                3
            ],
            And @@ Table[
                Implies[ TrueQ @ #[ "Inherited" ][ key ], TrueQ @ Lookup[ #[ "Settings" ], key ] ],
                { key, { "WorkspaceChat", "SidebarChat" } }
            ] &
        ];
        {
            Length @ configs,
            Union @ Map[
                Function[
                    config,
                    SameQ[
                        First @ hoverTestStubs[
                            config,
                            Wolfram`Chatbook`ChatModes`UI`Private`workspaceOrSidebarChatQ @ CellObject[ "test" ]
                        ],
                        First @ hoverTestStubs[
                            config,
                            Or @@ Lookup[
                                Wolfram`Chatbook`CurrentChatSettings @ CellObject[ "test" ],
                                { "WorkspaceChat", "SidebarChat" },
                                False,
                                TrueQ
                            ]
                        ]
                    ]
                ],
                configs
            ]
        }
    ],
    { _Integer? (# > 50 &), { True } },
    SameTest -> MatchQ,
    TestID   -> "WorkspaceOrSidebarChatQ-SameAsFullSettings"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*makeReformattedCellTaggingRules*)

(* The chat data has all messages, so the cell only gets an ID for it: *)
VerificationTest[
    $testReformattedRules = Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
        <| "LLMEvaluator" -> "Birdnardo", "Data" -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |> |>,
        "Hi there",
        Inherited,
        TextData[ "Hi there" ],
        Inherited
    ],
    <| "CellToStringData" -> "Hi there", "ChatDataID" -> _String, "LLMEvaluator" -> "Birdnardo" |>,
    SameTest -> MatchQ,
    TestID   -> "ReformattedCellTaggingRules-ChatDataID-GH#2138"
]

VerificationTest[
    First @ hoverTestStubs[
        <| "TaggingRules" -> $testReformattedRules |>,
        Wolfram`Chatbook`Common`getChatData @ CellObject[ "test" ]
    ],
    KeyValuePattern[ "Data" -> KeyValuePattern[ "Messages" -> { _, KeyValuePattern @ { "Role" -> "Assistant", "Content" -> "Hi there" } } ] ],
    SameTest -> MatchQ,
    TestID   -> "ReformattedCellTaggingRules-ChatData"
]

(* Pages only have what's needed when switching to them: the response, the icon of its persona, and the ID of its chat data,
   which is the same as the cell's: *)
VerificationTest[
    Module[ { rules },
        rules = Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
            <|
                "LLMEvaluator" -> <| "LLMEvaluatorName" -> "Birdnardo", "BasePrompt" -> "Long prompt" |>,
                "Data"         -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |>
            |>,
            "Hi there",
            "[WARNING]",
            TextData[ "Hi there" ],
            <| "Pages" -> <| 1 -> "abc" |>, "PageCount" -> 1, "CurrentPage" -> 1 |>
        ];
        { rules, BinaryDeserialize @ BaseDecode @ rules[ "PageData", "Pages", 2 ] } /. rules[ "ChatDataID" ] -> "id"
    ],
    {
        KeyValuePattern @ {
            "MessageTag"   -> "[WARNING]",
            "ChatDataID"   -> "id",
            "LLMEvaluator" -> "Birdnardo",
            "PageData"     -> KeyValuePattern @ { "PageCount" -> 2, "CurrentPage" -> 2 }
        },
        <| "Response" -> TextData[ "Hi there" ], "LLMEvaluator" -> "Birdnardo", "ChatDataID" -> "id" |>
    },
    SameTest -> MatchQ,
    TestID   -> "ReformattedCellTaggingRules-Pages-GH#2138"
]

(* No ID is written when there's no chat data: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$cloudNotebooks = True },
        Wolfram`Chatbook`SendChat`Private`makeReformattedCellTaggingRules[
            <| "Data" -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |> |>,
            "Hi there",
            Inherited,
            TextData[ "Hi there" ],
            Inherited
        ]
    ],
    <| "CellToStringData" -> "Hi there" |>,
    SameTest -> MatchQ,
    TestID   -> "ReformattedCellTaggingRules-NoChatData"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*assistantMessageButtons*)
VerificationTest[
    Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ],
    _DynamicModuleBox,
    SameTest -> MatchQ,
    TestID   -> "AssistantMessageButtons-Boxes"
]

(* The boxes are cached: *)
VerificationTest[
    MemberQ[
        DownValues @ Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons,
        HoldPattern[ Verbatim[ HoldPattern ][ Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ] ] :> _DynamicModuleBox ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "AssistantMessageButtons-Cached"
]

(* The cached boxes are the same as freshly generated ones: *)
VerificationTest[
    Module[ { cached },
        cached = Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ];
        Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ] =.;
        SameQ[ cached, Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ] ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "AssistantMessageButtons-CachedSameAsFresh"
]

(* Each combination of arguments gives its own buttons: *)
VerificationTest[
    Module[ { boxes, ids },
        boxes = Association @ Table[
            { feedback, sidebar } -> Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ feedback, sidebar ],
            { feedback, { True, False } },
            { sidebar, { True, False } }
        ];
        ids = Cases[ #, HoldPattern[ BoxID -> id_String ] :> id, Infinity, Heads -> True ] & /@ boxes;
        {
            CountDistinct @ Values @ boxes,
            Sort /@ ids,
            Cases[ #, HoldPattern @ ChatbookAction[ "RegenerateAssistantMessage", _, sidebar_ ] :> sidebar, Infinity ] & /@ boxes
        }
    ],
    {
        4,
        <|
            { True , True  } -> { "NARegenerateAssistantMessageButton", "NAThumbsDownButton", "NAThumbsUpButton" },
            { True , False } -> { "NARegenerateAssistantMessageButton", "NAThumbsDownButton", "NAThumbsUpButton" },
            { False, True  } -> { "NARegenerateAssistantMessageButton" },
            { False, False } -> { "NARegenerateAssistantMessageButton" }
        |>,
        <|
            { True , True  } -> { True },
            { True , False } -> { False },
            { False, True  } -> { True },
            { False, False } -> { False }
        |>
    },
    SameTest -> MatchQ,
    TestID   -> "AssistantMessageButtons-Arguments"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*attachAssistantMessageButtons*)

(* Notebook assistant window: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatEvaluationCell = None, Wolfram`Chatbook`Common`$dynamicText = False },
        hoverTestStubs[
            <|
                "Inherited"    -> <| "WorkspaceChat" -> True |>,
                "TaggingRules" -> $testReformattedRules
            |>,
            Wolfram`Chatbook`Common`attachAssistantMessageButtons @ CellObject[ "test" ]
        ]
    ],
    {
        CellObject[ "attached" ],
        {
            { "ACV", { TaggingRules, "ChatNotebookSettings", "WorkspaceChat" } },
            { "CV", { TaggingRules, "ChatDataID" } },
            "Cells",
            "NotebookDelete",
            { "ACV", Magnification },
            {
                "AttachCell",
                {
                    CellObject[ "test" ],
                    Cell[ BoxData[ b_ ], "ChatOutputTrayButtons", Magnification -> 1.0 ],
                    { Left, Bottom },
                    Offset[ { 8, 0 }, Automatic ],
                    { Left, Top },
                    RemovalConditions -> "MouseExit"
                }
            } /; b === Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ True, False ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "AttachAssistantMessageButtons-Workspace"
]

(* Sidebar, chat restored from history: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatEvaluationCell = None, Wolfram`Chatbook`Common`$dynamicText = False },
        hoverTestStubs[
            <|
                "Inherited"    -> <| "SidebarChat" -> True |>,
                "TaggingRules" -> <| |>,
                "CellTags"     -> { "SidebarTopCell" }
            |>,
            Wolfram`Chatbook`Common`attachAssistantMessageButtons @ CellObject[ "test" ]
        ]
    ],
    {
        CellObject[ "attached" ],
        {
            { "ACV", { TaggingRules, "ChatNotebookSettings", "WorkspaceChat" } },
            { "ACV", { TaggingRules, "ChatNotebookSettings", "SidebarChat" } },
            { "CV", { TaggingRules, "ChatDataID" } },
            { "CV", { TaggingRules, "ChatData" } },
            "Cells",
            "NotebookDelete",
            { "ACV", Magnification },
            {
                "AttachCell",
                {
                    CellObject[ "test" ],
                    Cell[ BoxData[ b_ ], "ChatOutputTrayButtons", Magnification -> 1.0 ],
                    { Left, Bottom },
                    Offset[ { 23, 30 }, Automatic ],
                    { Left, Top },
                    RemovalConditions -> "MouseExit"
                }
            } /; b === Wolfram`Chatbook`ChatModes`UI`Private`assistantMessageButtons[ False, True ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "AttachAssistantMessageButtons-Sidebar"
]

(* Regular chat notebooks don't get hover buttons: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatEvaluationCell = None, Wolfram`Chatbook`Common`$dynamicText = False },
        hoverTestStubs[
            <| "Settings" -> <| "WorkspaceChat" -> False, "SidebarChat" -> False |> |>,
            Wolfram`Chatbook`Common`attachAssistantMessageButtons @ CellObject[ "test" ]
        ]
    ],
    { Null, { { "ACV", _ }, { "ACV", _ }, "CurrentChatSettings" } },
    SameTest -> MatchQ,
    TestID   -> "AttachAssistantMessageButtons-ChatNotebook"
]

(* Nothing is attached while a chat is in progress, but the chat's end needs to know that the pointer entered a message
   (see finishChatOutputInPlace): *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`$ChatEvaluationCell           = CellObject[ "evaluating" ],
            Wolfram`Chatbook`Common`$dynamicText           = False,
            Wolfram`Chatbook`Common`$messageButtonsPending = False
        },
        Append[
            hoverTestStubs[
                <| "Inherited" -> <| "WorkspaceChat" -> True |> |>,
                Wolfram`Chatbook`Common`attachAssistantMessageButtons @ CellObject[ "test" ]
            ],
            Wolfram`Chatbook`Common`$messageButtonsPending
        ]
    ],
    { Null, { }, True },
    SameTest -> MatchQ,
    TestID   -> "AttachAssistantMessageButtons-ChatInProgress"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*replaceSidebarScrollingCell*)

(* The 15.0 front end crashes if the sidebar cell that contains the messages is replaced while buttons are attached to an
   answer. A headless front end has no sidebar, so an ordinary cell with the same inline cells stands in for it: *)
VerificationTest[
    (* Attaches buttons to an answer in a sidebar and evaluates action[ nbo, sidebarCell ]. Gives the number of attached
       buttons before that, and when the cell with the answer would be replaced. It isn't really replaced, since a crash
       would affect the tests that follow: *)
    countSidebarButtons[ action_ ] := UsingFrontEnd @ Module[ { nbo, sidebarCell, scrollingCell, count, before, after },
        nbo = CreateDocument[
            Cell[
                BoxData @ RowBox @ {
                    Cell[ "", "Text", CellTags -> "SidebarDockedCell" ],
                    Cell[
                        BoxData @ Cell[ "Answer", "NotebookAssistant`Sidebar`ChatOutput", CellTags -> "SidebarTopCell" ],
                        "Text",
                        CellTags -> "SidebarScrollingContentCell"
                    ],
                    Cell[ "", "Text", CellTags -> "SidebarChatInputCell" ]
                },
                "NotebookAssistant`Sidebar`NotebookAssistantSidebarCell"
            ],
            Visible -> False
        ];
        sidebarCell   = First @ Cells @ nbo;
        scrollingCell = First @ Cells[ sidebarCell, CellTags -> "SidebarScrollingContentCell" ];
        count[ ]     := Length @ Cells[ nbo, AttachedCell -> True, CellStyle -> "ChatOutputTrayButtons" ];
        CurrentChatSettings[ sidebarCell, "SidebarChat" ] = True;
        Wolfram`Chatbook`Common`attachAssistantMessageButtons @ First @ Cells @ scrollingCell;
        before = count[ ];
        WithCleanup[
            Block[
                { Wolfram`Chatbook`Common`sidebarNotebookWrite = If[ #1 === scrollingCell, after = count[ ] ] & },
                action[ nbo, sidebarCell ]
            ];
            { before, after },
            NotebookClose @ nbo
        ]
    ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ReplaceSidebarScrollingCell-Definitions"
]

(* The same function empties the sidebar when its chat is moved to a window: *)
VerificationTest[
    countSidebarButtons @ Function[ { nbo, sidebarCell },
        ReleaseHold @ Extract[ Wolfram`Chatbook`ChatModes`UI`Private`sidebarNewChatButton[ nbo, sidebarCell ], 2, Hold ]
    ],
    { 1, 0 },
    SameTest -> MatchQ,
    TestID   -> "ReplaceSidebarScrollingCell-NewChat-GH#2225"
]

VerificationTest[
    Block[
        {
            LoadChat = <|
                "ConversationUUID"  -> "ChatbookTestConversation",
                "ConversationTitle" -> "Test",
                "Messages"          -> { <| "Role" -> "User", "Content" -> "Hello" |> }
            |> &,
            Wolfram`Chatbook`Common`writeSidebarChatTitleCell = Null &
        },
        countSidebarButtons @ Function[ { nbo, sidebarCell },
            Wolfram`Chatbook`ChatModes`UI`Private`loadConversation[ nbo, sidebarCell, "ChatbookTestConversation" ]
        ]
    ],
    { 1, 0 },
    SameTest -> MatchQ,
    TestID   -> "ReplaceSidebarScrollingCell-History-GH#2225"
]

(* :!CodeAnalysis::EndBlock:: *)
