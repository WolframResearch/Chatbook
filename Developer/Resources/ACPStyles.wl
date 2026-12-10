(* ::Section::Closed:: *)
(*Package Header*)
Begin[ "Wolfram`ChatbookStylesheetBuilder`Private`" ];

(* Styles for agent (ACP) windows: Wolfram/ACPChat.nb inherits Wolfram/WorkspaceChat.nb and only replaces the
   notebook-level setup (docked cells, settings, event actions), makes ChatInput cells inert, and gives agent messages
   and code blocks the ACP window's buttons and agent messages the agent's logo. ACP cells use the standard templates
   (UserMessageBox, AssistantMessageBox[Active], the work group fold, the thoughts templates, ChatCodeBlockTemplate),
   so copied/converted cells render anywhere (with the other notebook's templates). *)

color = Wolfram`Chatbook`Common`color;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Docked Cells*)
$acpChatDockedCells = {
    (* Same style name as the notebook assistance window's progress stripe, but driven by the notebook-level busy flag
       ({TaggingRules, "ACP", "Busy"}), which the kernel sets while a turn is running. The animation runs entirely in
       the front end. *)
    With[
        {
            background  = LightDarkSwitched[ RGBColor[ "#128ED1" ], RGBColor[ "#7FC7FB" ] ],
            colorCenter = LightDarkSwitched[ RGBColor[ "#E0F2FC" ], RGBColor[ "#F5F5F5" ] ],
            colorEdges  = LightDarkSwitched[ RGBColor[ "#128ED1" ], RGBColor[ "#7FC7FB" ] ]
        },
        Cell[ BoxData @
            ToBoxes @ PaneSelector[
                {
                    True -> RawBoxes @ DynamicModuleBox[ { Typeset`v$$ = 0 },
                        OverlayBox[
                            {
                                AnimatorBox[ Dynamic[ Typeset`v$$ ], { 0, 1.2 }, AppearanceElements -> { }, ImageSize -> { 1, 1 }, DefaultDuration -> 2.5 ],
                                GraphicsBox[
                                    {
                                        Thickness[ 1 ],
                                        LineBox[
                                            Dynamic[ { { -0.2 + Typeset`v$$, 0 }, { -0.1 + Typeset`v$$, 0 }, { Typeset`v$$, 0 } } ],
                                            VertexColors -> { colorEdges, colorCenter, colorEdges }
                                        ]
                                    },
                                    AspectRatio      -> Full,
                                    Background       -> background,
                                    ImageMargins     -> 0,
                                    ImageSize        -> { Scaled[ 1 ], 15 },
                                    PlotRange        -> { { 0, 1 }, Automatic },
                                    PlotRangePadding -> None
                                ]
                            }
                        ],
                        DynamicModuleValues :> { }
                    ]
                },
                Dynamic @ AbsoluteCurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACP", "Busy" } ],
                Graphics[ Background -> background, ImageSize -> { 1, 1 } ],
                ImageSize -> Automatic
            ],
            "NotebookAssistant`TopStripe",
            Background       -> background,
            CellFrame        -> False,
            CellFrameMargins -> { { 0, 0 }, { 0, -5 } },
            CellMargins      -> 0,
            CellSize         -> { Automatic, 12 },
            Evaluator        -> None
        ]
    ],
    (* The toolbar is built by the kernel once (DestroyAfterEvaluation). Its Initialization attaches the input field and
       starts connecting. The options must match acpToolbarDockedCell in Source/Chatbook/ACP/UI.wl. *)
    Cell[
        BoxData @ DynamicBox[
            ToBoxes[
                Needs[ "Wolfram`Chatbook`" -> None ];
                Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "MakeACPChatDockedCell" ],
                StandardForm
            ],
            DestroyAfterEvaluation -> True
        ],
        CellFrame        -> 0,
        CellFrameMargins -> 0,
        CellMargins      -> { { -1, -5 }, { -1, -1 } },
        CellTags         -> "ACPToolbar",
        Magnification    -> Dynamic[ AbsoluteCurrentValue[ FrontEnd`EvaluationNotebook[ ], Magnification ] ]
    ]
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebook*)
Cell[
    StyleData[ "Notebook" ],
    DockedCells          -> $acpChatDockedCells,
    NotebookEventActions -> {
        ParentList,
        (* Disconnect the agent when the window is closed (the action only schedules the cleanup) *)
        "WindowClose" :> (
            Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "ACP", "WindowClosed", EvaluationNotebook[ ] ]
        )
    },
    TaggingRules -> <|
        "ChatNotebookSettings" -> <|
            $workspaceDefaultSettings,
            "ACPWindow"             -> True,
            "AppName"               -> "ACP",
            "AutoGenerateTitle"     -> False,
            "AutoSaveConversations" -> False
        |>
    |>,
    WindowTitle -> Dynamic @ FEPrivate`FrontEndResource[ "ChatbookStrings", "ACPWindowTitle" ]
]


Cell[
    StyleData[ "ACPChatStyleSheetInformation" ],
    TaggingRules -> <| "ACPChatStyleSheetVersion" -> $stylesheetVersion |>
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ChatInput*)

(* User messages are sent by the input field; they must never start the Chatbook LLM pipeline (e.g. through
   "Evaluate Cells" or Regenerate). *)
Cell[
    StyleData[ "ChatInput" ],
    CellEvaluationFunction -> (Null &),
    Evaluatable            -> False
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ACPAgentIcon*)

(* The logo of the window's agent. It takes the place of Chatbook's assistant icon at the top left of the agent's
   messages ($acpAgentMessageIcon) and is at the right of the toolbar ($acpAgentLogo in Source/Chatbook/ACP/UI.wl), so
   that the window doesn't look like a Wolfram assistant at a glance. OpenCode is the only agent so far: this is its
   logo (https://opencode.ai/brand: a 240 x 300 frame with a 60 wide stroke, whose inside is shaded below its top
   third), at its smallest size (16 x 20), in the colors of its light and dark logo files. To show other agents'
   logos, this template would switch on the window's agent. *)
Cell[
    StyleData[ "ACPAgentIcon" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ ToBoxes @ Graphics[
            {
                LightDarkSwitched[ RGBColor[ "#D2D2D2" ], RGBColor[ "#4B4B4B" ] ],
                Rectangle[ { 60, 60 }, { 180, 180 } ],
                LightDarkSwitched[ RGBColor[ "#1F1F1F" ], RGBColor[ "#EEEEEE" ] ],
                FilledCurve @ {
                    { Line @ { { 0, 0 }, { 240, 0 }, { 240, 300 }, { 0, 300 } } },
                    { Line @ { { 60, 60 }, { 180, 60 }, { 180, 240 }, { 60, 240 } } }
                }
            },
            AspectRatio      -> Automatic,
            BaselinePosition -> (Center -> Center),
            ImagePadding     -> None,
            ImageSize        -> { 16, 20 },
            PlotRange        -> { { 0, 240 }, { 0, 300 } },
            PlotRangePadding -> None
        ]
    }
]

(* The agent's logo at the top left of its messages, where Chatbook's assistant icon is (on the message frame's left
   line), on a backdrop of the message's background that hides the line behind the logo's open top *)
$acpAgentMessageIcon = FrameBox[
    TemplateBox[ { }, "ACPAgentIcon" ],
    Background   -> color @ "Blue_F9FDFF_1D1F21",
    FrameMargins -> 1,
    FrameStyle   -> None,
    ImageMargins -> { { 0, 0 }, { 0, 10 } },
    StripOnInput -> False
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AssistantMessageBox*)
(* WorkspaceChat.nb's, with the agent's logo, but hovering attaches the buttons of agent messages, which cannot be
   regenerated and are not sent as feedback (attachAssistantMessageButtons' third argument False), so that other windows
   need no front end call to tell agent messages apart *)
Cell[
    StyleData[ "AssistantMessageBox" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ TagBox[
            assistantMessageBoxFrame[ #, $acpAgentMessageIcon ],
            EventHandlerTag @ {
                "MouseEntered" :>
                    With[ { cell = EvaluationCell[ ] },
                        Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "AttachAssistantMessageButtons", cell, True, False ]
                    ],
                Method         -> "Preemptive",
                PassEventsDown -> Automatic,
                PassEventsUp   -> True
            }
        ]
    }
]

(* WorkspaceChat.nb's (the message of a running turn), with the agent's logo *)
Cell[
    StyleData[ "AssistantMessageBoxActive" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ assistantMessageBoxFrame[ #, $acpAgentMessageIcon ]
    }
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ChatCodeBlockTemplate*)

(* WorkspaceChat.nb's code block (WorkspaceStyles.wl) with the buttons of an external agent's code: Copy, and Insert for
   Wolfram Language code, but no Evaluate (codeBlockButtonRow[ "ACP", ... ] in Formatting/CodeBlockButtons.wl; the
   kernel refuses an evaluation from an ACP window's code block too, see codeBlockButtonAction). A code block copied
   into another notebook takes that notebook's template. *)
Cell[
    StyleData[ "ChatCodeBlockTemplate" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @
        GridBox[
            {
                {
                    FrameBox[
                        PaneBox[
                            #1,
                            AppearanceElements -> None,
                            ImageSize          -> { Scaled[ 1 ], UpTo[ 400 ] },
                            Scrollbars         -> Automatic
                        ],
                        Background   -> color @ "Gray100_10",
                        FrameMargins -> { { 10, 10 }, { 6, 6 } },
                        FrameStyle   -> Directive[ AbsoluteThickness[ 2 ], color @ "Blue_EBF3F7_37424A" ],
                        ImageMargins -> { { 0, 0 }, { 0, 8 } },
                        ImageSize    -> { Full, Automatic }
                    ]
                },
                { chatCodeBlockTemplateButtonFrame[ Wolfram`Chatbook`Common`codeBlockButtonBoxes[ "ACP" ] ] }
            },
            DefaultBaseStyle -> "Column",
            GridBoxAlignment -> { "Columns" -> { { Left } } },
            GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
            GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
        ]
    }
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
