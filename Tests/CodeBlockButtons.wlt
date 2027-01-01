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
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    $stylesheetDirectory = FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd" };

    (* The display function of a style in one of this repository's stylesheets: *)
    displayFunction[ file_, style_ ] := FirstCase[
        Import[ FileNameJoin @ Flatten @ { $stylesheetDirectory, file }, "NB" ],
        Cell[ StyleData[ style, ___ ], ___, TemplateBoxOptions -> KeyValuePattern[ DisplayFunction -> f_ ], ___ ] :> f,
        Missing[ "NotFound", style ],
        Infinity
    ];

    $codeBlockTemplates = <|
        "Chatbook"  -> displayFunction[ { "StyleSheets", "Chatbook.nb" }, "ChatCodeBlockTemplate" ],
        "Workspace" -> displayFunction[ { "StyleSheets", "Wolfram", "WorkspaceChat.nb" }, "ChatCodeBlockTemplate" ],
        "Sidebar"   -> displayFunction[ { "Assets", "Extensions", "CoreExtensions.nb" }, "NotebookAssistant`Sidebar`ChatCodeBlockTemplate" ]
    |>;

    (* Dynamics that need the main kernel to be drawn. Tooltips are left out, since they're only evaluated when they're
       shown. The rest must be evaluated by the front end: with Evaluator -> None, or only front end resources. *)
    kernelDynamics[ boxes_ ] := Cases[
        boxes /. TooltipBox[ b_, ___ ] :> b,
        ( DynamicBox | Dynamic )[ e_, opts___ ] /; And[
            FreeQ[ { opts }, Evaluator -> None ],
            ! MatchQ[ Unevaluated @ e, _FEPrivate`FrontEndResource | HoldPattern @ ToBoxes[ _FEPrivate`FrontEndResource, ___ ] ]
        ] :> HoldForm @ e,
        Infinity
    ];

    buttonActions[ boxes_ ] := Cases[ boxes, HoldPattern[ ButtonFunction :> ( _; _[ "CodeBlockButton", action_String, _ ] ) ] :> action, Infinity ];

    (* The buttons in a display function's pane selector for plain text (True) or other code (False): *)
    languagePane[ f_, textQ_ ] := FirstCase[
        f,
        PaneSelectorBox[ { True -> text_, False -> code_ }, Dynamic[ t_, ___ ], ___ ] /; ! FreeQ[ HoldComplete @ t, "plaintext" ] :>
            If[ textQ, text, code ],
        Missing[ ],
        Infinity
    ];

    (* Evaluates a front end test of the display functions (the FEPrivate functions they use) for a language: *)
    feEvaluate[ HoldComplete[ expr_ ], lang_ ] := ReleaseHold[
        HoldComplete[ expr ] /. Slot[ 2 ] -> lang /. {
            FEPrivate`MemberQ -> MemberQ,
            FEPrivate`ToLowerCase -> ToLowerCase,
            FEPrivate`SameQ -> SameQ,
            FEPrivate`If -> If,
            FEPrivate`Switch -> Switch
        }
    ];

    (* The selected pane's content, for a pane selector whose value is `test`: *)
    selectedPane[ PaneSelectorBox[ panes_, Dynamic[ test_, ___ ], ___ ], lang_ ] :=
        Lookup[ panes, feEvaluate[ HoldComplete @ test, lang ], None ];

    feEvaluateAll[ test_, langs_List ] := Table[ feEvaluate[ test, lang ], { lang, langs } ];

    languageTest[ f_, which_ ] := FirstCase[
        f,
        PaneSelectorBox[ _, Dynamic[ test_, ___ ], ___ ] /; which[ HoldComplete @ test ] :> HoldComplete @ test,
        Missing[ ],
        Infinity
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

VerificationTest[
    MatchQ[ #, _Function ] & /@ $codeBlockTemplates,
    <| "Chatbook" -> True, "Workspace" -> True, "Sidebar" -> True |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockTemplates-Found"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*No Main Kernel*)

(* The buttons are drawn without the main kernel, which is busy until a chat finishes. Before, they were a
   DynamicBox[ToBoxes @ floatingButtonGrid[...]], which needed the main kernel to draw them. *)
VerificationTest[
    kernelDynamics /@ $codeBlockTemplates,
    <| "Chatbook" -> { }, "Workspace" -> { }, "Sidebar" -> { } |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-No-Main-Kernel-Dynamics"
]

(* When an answer is copied, the front end lays out the cell again for each DynamicBox and DynamicModuleBox. With the ones
   in the buttons, copying an answer with an opened tool call took more than ten minutes: *)
VerificationTest[
    Cases[ # /. TooltipBox[ b_, ___ ] :> b, _DynamicBox | _DynamicModuleBox, Infinity ] & /@ $codeBlockTemplates,
    <| "Chatbook" -> { }, "Workspace" -> { }, "Sidebar" -> { } |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-No-DynamicBox-GH#2228"
]

(* On Windows, a clicked button kept its pressed look until the pointer left it, if the look only depended on
   "MouseButtonTest" (see buttonMouseover): *)
VerificationTest[
    Union @ Cases[ #, FEPrivate`If[ test_, "Pressed", "Hover" ] :> FreeQ[ HoldComplete @ test, "MousePosition" ], Infinity ] & /@
        $codeBlockTemplates,
    <| "Chatbook" -> { False }, "Workspace" -> { False }, "Sidebar" -> { False } |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-Pressed-Look-Ends-GH#2228"
]

VerificationTest[
    FreeQ[ #, Wolfram`Chatbook`Common`floatingButtonGrid ] & /@ $codeBlockTemplates,
    <| "Chatbook" -> True, "Workspace" -> True, "Sidebar" -> True |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-No-FloatingButtonGrid"
]

(* The template's slots are only the code (#1) and its language (#2), so tooltip annotation functions aren't left in: *)
VerificationTest[
    Union @ Cases[ #, _Slot, Infinity ] & /@ $codeBlockTemplates,
    <| "Chatbook" -> { #1, #2 }, "Workspace" -> { #1, #2 }, "Sidebar" -> { #1, #2 } |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-Only-Template-Slots"
]

(* In the assistant window and sidebar, the tooltip of the evaluate button names the target notebook. Finding it can
   scan all open notebooks, so it's only looked up when the tooltip is shown, and it only tracks front end values: *)
VerificationTest[
    Flatten[
        Cases[
            #,
            TooltipBox[ _, tip_, ___ ] :> Cases[ tip, DynamicBox[ e_, opts___ ] /; ! FreeQ[ HoldComplete @ e, "CodeBlockTargetLabel" ] :> { opts }, Infinity ],
            Infinity
        ],
        1
    ] & /@ KeyTake[ $codeBlockTemplates, { "Workspace", "Sidebar" } ],
    <|
        "Workspace" -> { { TrackedSymbols :> { } } },
        "Sidebar"   -> { { TrackedSymbols :> { } } }
    |>,
    SameTest -> MatchQ,
    TestID   -> "Workspace-Tooltip-TrackedSymbols"
]

(* At that point, it names the focused notebook: *)
VerificationTest[
    Block[ { GetFocusedNotebook, AbsoluteCurrentValue },
        GetFocusedNotebook[ NotebookObject[ "na" ] ] := NotebookObject[ "user" ];
        GetFocusedNotebook[ NotebookObject[ "empty" ] ] := None;
        AbsoluteCurrentValue[ NotebookObject[ "user" ], WindowTitle ] := "My Notebook";
        {
            Wolfram`Chatbook`ChatbookAction[ "CodeBlockTargetLabel", NotebookObject[ "na" ] ],
            Wolfram`Chatbook`ChatbookAction[ "CodeBlockTargetLabel", NotebookObject[ "empty" ] ]
        }
    ],
    {
        Dynamic[
            _Function[
                "FormattingInsertContentAndEvaluateWorkspaceChatTooltip",
                { "1" -> Row[ { ___, Style[ "My Notebook", FontWeight -> Bold ], ___ } ] },
                HoldPattern @ FrontEndResource[ __ ]
            ],
            ___
        ],
        Wolfram`Chatbook`Common`tr[ "FormattingInsertContentAndEvaluateWorkspaceChatTooltipNew" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Workspace-Tooltip-Names-Focused-Notebook"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Buttons*)
VerificationTest[
    {
        buttonActions @ languagePane[ $codeBlockTemplates[ "Chatbook" ], False ],
        buttonActions @ languagePane[ $codeBlockTemplates[ "Chatbook" ], True ],
        (* One evaluate button for Wolfram Language and one for external languages, and none for other languages: *)
        FirstCase[
            languagePane[ $codeBlockTemplates[ "Chatbook" ], False ],
            PaneSelectorBox[ panes: { ("Wolfram"|"External" -> _).. }, ___ ] :> Map[ buttonActions, Association @ panes ],
            Missing[ ],
            Infinity
        ]
    },
    {
        { "Evaluate", "Evaluate", "Insert", "Copy" },
        { "Insert", "Copy" },
        <| "Wolfram" -> { "Evaluate" }, "External" -> { "Evaluate" } |>
    },
    SameTest -> MatchQ,
    TestID   -> "ChatNotebook-Button-Actions"
]

VerificationTest[
    Table[
        {
            buttonActions @ languagePane[ $codeBlockTemplates[ t ], False ],
            buttonActions @ languagePane[ $codeBlockTemplates[ t ], True ]
        },
        { t, { "Workspace", "Sidebar" } }
    ],
    ConstantArray[ { { "Copy", "Evaluate" }, { "Copy" } }, 2 ],
    SameTest -> MatchQ,
    TestID   -> "Workspace-Button-Actions"
]

(* Plain text code blocks have no evaluate button: *)
VerificationTest[
    With[ { test = languageTest[ $codeBlockTemplates[ "Chatbook" ], ! FreeQ[ #, "plaintext" ] & ] },
        feEvaluateAll[ test, { "text", "Text", "plaintext", "Wolfram", "Python", "" } ]
    ],
    { True, True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "PlainText-Language-Test"
]

$evaluateLanguages = { "Wolfram", "wl", "Mathematica", "WOLFRAM LANGUAGE", "Python", "SQL-JDBC", "JS", "Javascript", "bash", "Haskell", "text", "" };

(* The evaluate button is only shown for Wolfram Language and supported external languages, including aliases: *)
VerificationTest[
    With[ { test = languageTest[ $codeBlockTemplates[ "Workspace" ], ! FreeQ[ #, FEPrivate`SameQ ] & ] },
        feEvaluateAll[ test, $evaluateLanguages ]
    ],
    { True, True, True, True, True, True, True, True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "Workspace-Evaluate-Language-Test"
]

(* In chat notebooks, Wolfram Language has the "Insert and evaluate" button with the evaluate icon and external languages
   the same button with their icon: *)
VerificationTest[
    With[ { test = languageTest[ $codeBlockTemplates[ "Chatbook" ], ! FreeQ[ #, "External" ] & ] },
        feEvaluateAll[ test, $evaluateLanguages ]
    ],
    {
        "Wolfram", "Wolfram", "Wolfram", "Wolfram",
        "External", "External", "External", "External", "External",
        None, None, None
    },
    SameTest -> MatchQ,
    TestID   -> "ChatNotebook-Evaluate-Language-Test"
]

(* External languages use the icons from $languageIcons: *)
VerificationTest[
    With[
        {
            selector = FirstCase[
                $codeBlockTemplates[ "Chatbook" ],
                p: PaneSelectorBox[ { ___, "Python" -> _, ___ }, ___ ] :> p,
                Missing[ ],
                Infinity
            ]
        },
        Table[
            FirstCase[ selectedPane[ selector, lang ], FEPrivate`FrontEndResource[ "ChatbookExpressions", n_ ] :> n, None, Infinity ],
            { lang, { "Python", "SQL-JDBC", "js", "Bash", "Wolfram", "Other" } }
        ]
    ],
    {
        "ExternalLanguageIconPython",
        "ExternalLanguageIconSQLJDBC",
        "ExternalLanguageIconNodeJS",
        "ExternalLanguageIconShell",
        "WorkspaceCodeBlockInsertAndEvaluate",
        None
    },
    SameTest -> MatchQ,
    TestID   -> "External-Language-Icons"
]

(* Every evaluate button has the "Insert and evaluate" label, also when its icon is an external language's: *)
VerificationTest[
    Map[
        Function[ f,
            Cases[
                FirstCase[
                    languagePane[ f, False ],
                    PaneSelectorBox[ panes: { ("Wolfram"|"External"|True -> _).. }, ___ ] :> panes,
                    { },
                    Infinity
                ],
                (key_ -> pane_) :> key -> ! FreeQ[
                    pane,
                    FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingInsertContentAndEvaluateLabel" ]
                ]
            ]
        ],
        $codeBlockTemplates
    ],
    <|
        "Chatbook"  -> { "Wolfram" -> True, "External" -> True },
        "Workspace" -> { True -> True },
        "Sidebar"   -> { True -> True }
    |>,
    SameTest -> MatchQ,
    TestID   -> "Evaluate-Buttons-Labeled"
]

(* A front end resource with a computed name is drawn as an unknown "FEPrivateFrontEndResource" box in content that's
   updated asynchronously, so the code block buttons only use fixed names: *)
VerificationTest[
    Cases[ #, FEPrivate`FrontEndResource[ _, Except[ _String ] ], Infinity ] & /@ $codeBlockTemplates,
    <| "Chatbook" -> { }, "Workspace" -> { }, "Sidebar" -> { } |>,
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtons-Fixed-Resource-Names"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cloud*)

(* Cloud notebooks keep the buttons made in the kernel: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$cloudNotebooks = True },
        Wolfram`Chatbook`Common`codeBlockTemplate[ Cell[ "x", "ChatCode" ], "Wolfram" ]
    ],
    TemplateBox[
        { Cell[ "x", "ChatCode" ], "Wolfram" },
        "ChatCodeBlockTemplate",
        DisplayFunction -> f_Function /; ! FreeQ[ f, Wolfram`Chatbook`Common`floatingButtonGrid ]
    ],
    SameTest -> MatchQ,
    TestID   -> "Cloud-Uses-Kernel-Buttons"
]

VerificationTest[
    Wolfram`Chatbook`Common`codeBlockTemplate[ Cell[ "x", "ChatCode" ], "Wolfram" ],
    TemplateBox[ { Cell[ "x", "ChatCode" ], "Wolfram" }, "ChatCodeBlockTemplate" ],
    SameTest -> MatchQ,
    TestID   -> "Desktop-Uses-Stylesheet-Buttons"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*currentChatContainerSetting*)
VerificationTest[
    (*
        A minimal simulated front end. Each model lists cells and notebooks with their explicit "ChatNotebookSettings"
        tagging rules, and AbsoluteCurrentValue inherits them from the cell, its style, its notebook, and then the front
        end. Calls to Cells (the chat delimiter search) are counted in $calls.
    *)
    $calls = <| |>;
    countCall[ name_ ] := $calls[ name ] = Lookup[ $calls, name, 0 ] + 1;

    toSettings[ as_Association ] := as;
    toSettings[ _ ] := <| |>;

    explicitSettings[ cell_CellObject ] := toSettings @ $model[ "Cells", cell, "Settings" ];
    explicitSettings[ nbo_NotebookObject ] := toSettings @ $model[ "Notebooks", nbo, "Settings" ];

    styleSettings[ cell_CellObject ] := toSettings @ Lookup[ $styleSettings, $model[ "Cells", cell, "Style" ] ];
    $styleSettings = <| "ChatDelimiter" -> <| "ChatDelimiter" -> True |> |>;

    settingsChain[ cell_CellObject ] := Join[
        { explicitSettings @ cell, styleSettings @ cell },
        settingsChain @ $model[ "Cells", cell, "Notebook" ]
    ];
    settingsChain[ nbo_NotebookObject ] := { explicitSettings @ nbo, <| "InheritanceTest" -> True |> };

    ancestors[ cell_CellObject ] := DeleteCases[
        Rest @ NestWhileList[ Lookup[ $model[ "Cells", # ], "Parent", None ] &, cell, MatchQ[ _CellObject ] ],
        None
    ];

    withFakeFrontEnd // Attributes = { HoldRest };
    withFakeFrontEnd[ model_, eval_ ] := Block[
        {
            $model = model,
            AbsoluteCurrentValue, Cells, CurrentValue, Developer`CellInformation, EvaluationCell, Notebooks, ParentCell
        },
        EvaluationCell[ ] := $model[ "EvaluationCell" ];
        ParentCell[ cell_CellObject ] := Lookup[ $model[ "Cells", cell ], "Parent", None ];
        ParentCell[ cell_CellObject, All ] := ancestors @ cell;
        Cells[ nbo_NotebookObject ] := ( countCall[ "Cells" ]; $model[ "Notebooks", nbo, "Cells" ] );
        Notebooks[ cell_CellObject ] := $model[ "Cells", cell, "Notebook" ];
        CurrentValue[ objs_List, spec_ ] := CurrentValue[ #, spec ] & /@ objs;
        CurrentValue[ obj_, { TaggingRules, "ChatNotebookSettings", key_ } ] := Lookup[ explicitSettings @ obj, key, Inherited ];
        CurrentValue[ obj_, { TaggingRules, "ChatNotebookSettings" } ] := explicitSettings @ obj;
        AbsoluteCurrentValue[ objs_List, spec_ ] := AbsoluteCurrentValue[ #, spec ] & /@ objs;
        AbsoluteCurrentValue[ obj_, { TaggingRules, "ChatNotebookSettings", key_ } ] :=
            FirstCase[ Lookup[ settingsChain @ obj, key, Inherited ], Except[ Inherited ], Inherited ];
        AbsoluteCurrentValue[ obj_, { TaggingRules, "ChatNotebookSettings" } ] := Association @ Reverse @ settingsChain @ obj;
        Developer`CellInformation[ cells_List ] := Developer`CellInformation /@ cells;
        Developer`CellInformation[ cell_CellObject ] := { "Style" -> $model[ "Cells", cell, "Style" ] };
        eval
    ];

    (* Notebook assistant window: *)
    $workspaceModel = <|
        "Notebooks" -> <|
            NotebookObject[ "na" ] -> <| "Settings" -> <| "WorkspaceChat" -> True |>, "Cells" -> { CellObject[ "na1" ], CellObject[ "na2" ] } |>
        |>,
        "Cells" -> <|
            CellObject[ "na1" ]  -> <| "Style" -> "ChatInput", "Notebook" -> NotebookObject[ "na" ] |>,
            CellObject[ "na2" ]  -> <| "Style" -> "ChatOutput", "Notebook" -> NotebookObject[ "na" ] |>,
            CellObject[ "code" ] -> <| "Style" -> "ChatCodeBlock", "Notebook" -> NotebookObject[ "na" ], "Parent" -> CellObject[ "na2" ] |>
        |>,
        "EvaluationCell" -> CellObject[ "code" ]
    |>;

    (* Notebook assistant sidebar in a user notebook: *)
    $sidebarModel = <|
        "Notebooks" -> <|
            NotebookObject[ "user" ] -> <| "Settings" -> Inherited, "Cells" -> { CellObject[ "u1" ] } |>
        |>,
        "Cells" -> <|
            CellObject[ "u1" ]      -> <| "Style" -> "Input", "Notebook" -> NotebookObject[ "user" ] |>,
            CellObject[ "sidebar" ] -> <|
                "Style"    -> "NotebookAssistant`Sidebar`NotebookAssistantSidebarCell",
                "Notebook" -> NotebookObject[ "user" ],
                "Settings" -> <| "SidebarChat" -> True |>
            |>,
            CellObject[ "scroll" ] -> <|
                "Style"    -> "NotebookAssistant`Sidebar`ScrollingContentCell",
                "Notebook" -> NotebookObject[ "user" ],
                "Parent"   -> CellObject[ "sidebar" ]
            |>,
            CellObject[ "sbOut" ] -> <|
                "Style"    -> "NotebookAssistant`Sidebar`ChatOutput",
                "Notebook" -> NotebookObject[ "user" ],
                "Parent"   -> CellObject[ "scroll" ]
            |>,
            CellObject[ "code" ] -> <| "Style" -> "ChatCodeBlock", "Notebook" -> NotebookObject[ "user" ], "Parent" -> CellObject[ "sbOut" ] |>
        |>,
        "EvaluationCell" -> CellObject[ "code" ]
    |>;

    (* Chat notebook with a chat delimiter that has its own settings: *)
    $chatNotebookModel = <|
        "Notebooks" -> <|
            NotebookObject[ "chat" ] -> <|
                "Settings" -> <| "LLMEvaluator" -> "CodeAssistant" |>,
                "Cells"    -> { CellObject[ "c1" ], CellObject[ "c2" ], CellObject[ "c3" ], CellObject[ "c4" ] }
            |>
        |>,
        "Cells" -> <|
            CellObject[ "c1" ]   -> <| "Style" -> "ChatInput", "Notebook" -> NotebookObject[ "chat" ] |>,
            CellObject[ "c2" ]   -> <| "Style" -> "ChatDelimiter", "Notebook" -> NotebookObject[ "chat" ], "Settings" -> <| "Model" -> "gpt-4o" |> |>,
            CellObject[ "c3" ]   -> <| "Style" -> "ChatInput", "Notebook" -> NotebookObject[ "chat" ] |>,
            CellObject[ "c4" ]   -> <| "Style" -> "ChatOutput", "Notebook" -> NotebookObject[ "chat" ] |>,
            CellObject[ "code" ] -> <| "Style" -> "ChatCodeBlock", "Notebook" -> NotebookObject[ "chat" ], "Parent" -> CellObject[ "c4" ] |>
        |>,
        "EvaluationCell" -> CellObject[ "code" ]
    |>;

    containerSettings[ ] :=
        With[ { cell = Wolfram`Chatbook`Common`topParentCell @ EvaluationCell[ ] },
            Wolfram`Chatbook`Common`currentChatContainerSetting[ cell, # ] & /@ { "WorkspaceChat", "SidebarChat" }
        ];

    fullSettings[ ] :=
        With[ { cell = Wolfram`Chatbook`Common`topParentCell @ EvaluationCell[ ] },
            CurrentChatSettings[ cell, # ] & /@ { "WorkspaceChat", "SidebarChat" }
        ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "FakeFrontEnd-Definitions"
]

(* The evaluate button in the sidebar inserts into the sidebar's notebook: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`insertCodeBelow = List },
        withFakeFrontEnd[ #, Wolfram`Chatbook`Common`codeBlockButtonAction[ "Evaluate", CellObject[ "code" ] ] ] & /@
            { $workspaceModel, $sidebarModel, $chatNotebookModel }
    ],
    { { CellObject[ "code" ], True }, { CellObject[ "code" ], "Sidebar" }, { CellObject[ "code" ], True } },
    SameTest -> MatchQ,
    TestID   -> "CodeBlockButtonAction-Evaluate-Target"
]

(* Gives the same values as CurrentChatSettings for cells in each kind of chat container: *)
VerificationTest[
    Table[
        withFakeFrontEnd[ model, containerSettings[ ] === fullSettings[ ] ],
        {
            model,
            {
                $workspaceModel,
                $sidebarModel,
                $chatNotebookModel,
                (* Explicit values on the cell itself take precedence: *)
                <| $workspaceModel, "Cells" -> <| $workspaceModel[ "Cells" ], CellObject[ "na2" ] -> <| "Style" -> "ChatOutput", "Notebook" -> NotebookObject[ "na" ], "Settings" -> <| "WorkspaceChat" -> False |> |> |> |>,
                <| $sidebarModel, "Cells" -> <| $sidebarModel[ "Cells" ], CellObject[ "sbOut" ] -> <| $sidebarModel[ "Cells", CellObject[ "sbOut" ] ], "Settings" -> <| "SidebarChat" -> False |> |> |> |>,
                (* A notebook can also mark itself as a sidebar chat: *)
                <| $chatNotebookModel, "Notebooks" -> <| NotebookObject[ "chat" ] -> <| $chatNotebookModel[ "Notebooks", NotebookObject[ "chat" ] ], "Settings" -> <| "SidebarChat" -> True |> |> |> |>
            }
        }
    ],
    { True, True, True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "CurrentChatContainerSetting-Matches-CurrentChatSettings"
]

VerificationTest[
    withFakeFrontEnd[ #, containerSettings[ ] ] & /@ { $workspaceModel, $sidebarModel, $chatNotebookModel },
    { { True, Inherited }, { Inherited, True }, { Inherited, Inherited } },
    SameTest -> MatchQ,
    TestID   -> "CurrentChatContainerSetting-Values"
]

VerificationTest[
    Block[ { $calls = <| |> },
        withFakeFrontEnd[ $chatNotebookModel, containerSettings[ ] ];
        $calls
    ],
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "CurrentChatContainerSetting-No-Delimiter-Search"
]

(* :!CodeAnalysis::EndBlock:: *)
