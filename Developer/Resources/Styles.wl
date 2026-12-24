(* ::Package:: *)

Begin[ "Wolfram`ChatbookStylesheetBuilder`Private`" ];


color = Wolfram`Chatbook`Common`color;
System`CellFrameRoundingRadius; (* in case stylesheets build prior to 15.0 *)


(* ::Section::Closed:: *)
(*Resources*)


(* ::Subsection::Closed:: *)
(*tr suppport *)


tr[name_?StringQ] := Dynamic[FEPrivate`FrontEndResource["ChatbookStrings", name]]


(* ::Section::Closed:: *)
(*Notebook*)


Cell[
    StyleData[ "Notebook" ],
    TaggingRules -> <| "ChatNotebookSettings" -> <| |> |>,

    CellTrayWidgets -> <|
        "GearMenu"     -> <| "Condition" -> False |>,
        "ChatWidget"   -> <|
            "Type"    -> "Focus",
            "Content" -> Cell[ BoxData @ TemplateBox[ { }, "ChatWidgetButton" ], "ChatWidget" ]
        |>
    |>,

    ComponentwiseContextMenu -> <|
        "CellBracket" -> contextMenu[ { $excludeMenuItem, Delimiter }, "CellBracket" ],
        "CellGroup"   -> contextMenu[ { $excludeMenuItem, Delimiter }, "CellGroup" ],
        "CellRange"   -> contextMenu[ { $excludeMenuItem, Delimiter }, "CellRange" ]
    |>
]


Cell[
    StyleData[ "ChatStyleSheetInformation" ],
    TaggingRules -> <| "StyleSheetVersion" -> $stylesheetVersion |>
]



(* ::Section::Closed:: *)
(*Text*)


Cell[
    StyleData[ "NotebookAssistant`Text" ],
    ContextMenu -> contextMenu[ "Text" ],
    CellMargins -> { { 66, 10 }, { 7, 8 } },
    FontFamily -> "Source Sans Pro",
    FontSize -> 15,
    LineSpacing -> { 1, 3 },
    TabSpacings -> { 2.5 }
]



(* ::Section::Closed:: *)
(*Input*)


Cell[
    StyleData[ "Input" ],
    StyleKeyMapping -> {
        "~" -> "ChatDelimiter",
        "'" -> "ChatInput",
        "=" -> "WolframAlphaShort",
        "*" -> "Item",
        ">" -> "ExternalLanguageDefault"
    },
    CellEpilog :> With[ { $CellContext`cell = (FinishDynamic[ ]; EvaluationCell[ ]) },
        Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "AIAutoAssist", $CellContext`cell ]
    ]
]



(* ::Section::Closed:: *)
(*Output*)


Cell[
    StyleData[ "Output" ],
    CellTrayWidgets -> <| "GearMenu" -> <| "Condition" -> False |> |>
]



(* ::Section::Closed:: *)
(*Message*)


Cell[
    StyleData[ "Message" ],
    CellTrayWidgets -> <| "GearMenu" -> <| "Condition" -> False |> |>
]



(* ::Section::Closed:: *)
(*Chat Input Styles*)


(* ::Subsection::Closed:: *)
(*FramedChatCell*)


Cell[
    StyleData[ "FramedChatCell", StyleDefinitions -> StyleData[ "NotebookAssistant`Text" ] ],
    AutoQuoteCharacters      -> { },
    CellFrame                -> 1.75,
    CellFrameColor           -> color @ "Blue_ECF0F5_48505F",
    CellFrameMargins         -> { { 12, 25 }, { 8, 8 } },
    CellFrameRoundingRadius  -> 8,
    PasteAutoQuoteCharacters -> { },
    ShowCellLabel            -> False,
    ShowGroupOpener          -> { },
    TaggingRules             -> <| "ChatNotebookSettings" -> <| |> |>
]



(* ::Subsection::Closed:: *)
(*ChatInput*)


Cell[
    StyleData[ "ChatInput", StyleDefinitions -> StyleData[ "FramedChatCell" ] ],
    CellFrameColor        -> color @ "Blue_B1D5E8_607D8F",
    CellFrameLabelMargins -> -32,
    CellGroupingRules     -> "InputGrouping",
    CellMargins           -> { { 66, 32 }, { 1, 8 } },
    CellTrayWidgets       -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    CounterIncrements     -> { "ChatInputCount" },
    Evaluatable           -> True,
    MenuSortingValue      -> 1543,
    StyleKeyMapping       -> { "~" -> "ChatDelimiter", "=" -> "WolframAlphaShort", "*" -> "Item", ">" -> "ExternalLanguageDefault" },
    TaggingRules          -> <| "ChatNotebookSettings" -> <| |> |>,
    CellFrameLabels -> {
        {
            None,
            Cell[
                BoxData[
                    DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "SendChatButton" ][ #1, { 24, 24 }, 12, 18 ] ]&[
                        color @ "Blue_B1D5E8_607D8F"
                    ]
                ],
                Background -> None
            ]
        },
        { None, None }
    },
	CellDingbat -> TemplateBox[ { }, "ChatInputCellDingbat" ],
    CellEvaluationFunction -> Function @ With[ { $CellContext`cell = (FinishDynamic[ ]; EvaluationCell[ ]) },
        Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "EvaluateChatInput", $CellContext`cell ]
    ],
    CellEventActions -> {
        (* Insert persona prompt input template: *)
        { "KeyDown", "@" } :> With[ { $CellContext`cell = EvaluationCell[ ] },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "InsertInlineReference", "PersonaTemplate", $CellContext`cell ]
        ]
        ,
        (* Insert function prompt input template: *)
        { "KeyDown", "!" } :> With[ { $CellContext`cell = EvaluationCell[ ] },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "InsertInlineReference", "FunctionTemplate", $CellContext`cell ]
        ]
        ,
        (* Insert modifier prompt input template: *)
        { "KeyDown", "#" } :> With[ { $CellContext`cell = EvaluationCell[ ] },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "InsertInlineReference", "ModifierTemplate", $CellContext`cell ]
        ]
        ,
        (* Insert WL code input template: *)
        { "KeyDown", "\\" } :> With[ { $CellContext`cell = EvaluationCell[ ] },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "InsertInlineReference", "WLTemplate", $CellContext`cell ]
        ]
        ,
        (* the following three events swap the effects of Enter and Shift+Enter, PassEventsDown -> False is also needed *)
        "ReturnKeyDown" :> If[ FE`Evaluate @ FEPrivate`Runtime`CurrentEnvironment[]["Name"] =!= "Player", MathLink`CallFrontEnd @ FrontEnd`CellEvaluate @ EvaluationCell[ ] ]
        ,
        { "MenuCommand", "HandleShiftReturn" } :> NotebookWrite[ InputNotebook[ ], "\n" ]
        ,
        { "MenuCommand", "EvaluateCells" } :> NotebookWrite[ InputNotebook[ ], "\n" ]
        ,
        PassEventsDown -> False
    }
]


(* ::Subsubsection::Closed:: *)
(*ChatInputCellDingbat*)


Cell[
    StyleData[ "ChatInputCellDingbat" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ ToBoxes @ Wolfram`Chatbook`UI`MakeChatInputCellDingbat[ ]
    }
]



(* ::Subsection::Closed:: *)
(*SideChat*)


(* By using negative margins on the FrameLabels and CellDingbat,
    we're able to pull the CellFrame completely across the top of the cell.
    We adjust the CellMargins and CellFrameMargins to compensate.
    We use Background in order to coerce all frames to exist as invisible edges,
    otherwise the CellFrameMargin wouldn't work. *)
Cell[
    StyleData[ "SideChat", StyleDefinitions -> StyleData[ "ChatInput" ] ],
    MenuSortingValue      -> 1544,
    Background            -> Transparent,
    CellDingbat           -> TemplateBox[ { }, "ChatInputCellDingbat" ],
    CellDingbatMargin     -> -20,
    CellFrame             -> { { 0, 0 }, { 0, 2.5 } },
    CellFrameLabels       -> { { "", Inherited }, { Inherited, Inherited } },
    CellFrameLabelMargins -> { { -25, -45 }, { 0, 0 } },
    CellFrameMargins      -> { {  62, Inherited }, { Inherited, 10 } },
    CellMargins           -> { {  42,  32 }, { Inherited, Inherited } },
    CellTrayWidgets       -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    CounterIncrements     -> { },
    StyleKeyMapping       -> { "~" -> "ChatDelimiter", "'" -> "ChatInput" },
    TaggingRules          -> <| "ChatNotebookSettings" -> <| "IncludeHistory" -> False |> |>
]



(* ::Subsection::Closed:: *)
(*ChatQuery*)


Cell[
    StyleData[ "ChatQuery", StyleDefinitions -> StyleData[ "ChatInput" ] ],
    CellDingbat     -> DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatQueryIcon" ],
    CellTrayWidgets -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    StyleKeyMapping -> { "~" -> "ChatDelimiter", "'" -> "ChatInput" },
    TaggingRules    -> <| "ChatNotebookSettings" -> <| |> |>
]



(* ::Subsection::Closed:: *)
(*ChatSystemInput*)


Cell[
    StyleData[ "ChatSystemInput", StyleDefinitions -> StyleData[ "ChatInput" ] ],
    CellDingbat       -> DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatSystemIcon" ],
    CellFrame         -> 1,
    CellFrameStyle    -> Dashing @ { Small, Small },
    CellTrayWidgets   -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    CounterIncrements -> { },
    MenuSortingValue  -> 1545,
    StyleKeyMapping   -> { "~" -> "ChatDelimiter", "'" -> "ChatInput" },
    TaggingRules      -> <| "ChatNotebookSettings" -> <| |> |>
]



(* ::Section::Closed:: *)
(*Chat Output Styles*)


(* ::Subsection::Closed:: *)
(*ChatOutput*)


Cell[
    StyleData[ "ChatOutput", StyleDefinitions -> StyleData[ "FramedChatCell" ] ],
    Background           -> color @ "Blue_F9FDFF_1D1F21",
    CellAutoOverwrite    -> True,
    CellDingbat          -> TemplateBox[ { }, "ChatOutputCellDingbat" ],
    CellDingbatMargin    -> 6.5, (* the ChatInput dingbat is a button with frame margins so nudge over the output *)
    CellElementSpacings  -> { "CellMinHeight" -> 0, "ClosedCellHeight" -> 0 },
    CellFrameColor       -> color @ "Blue_EBF3F7_37424A",
    CellGroupingRules    -> "OutputGrouping",
    CellMargins          -> { { 66, 25 }, { 12, 5 } },
    CodeAssistOptions    -> { "AutoDetectHyperlinks" -> False },
    GeneratedCell        -> True,
    Graphics3DBoxOptions -> { ImageSizeRaw -> { { 300 }, { 220 } } },
    GraphicsBoxOptions   -> { ImageSizeRaw -> { { 300 }, { 220 } } },
    LanguageCategory     -> None,
    LineSpacing          -> { 1.1, 0, 2 },
    ShowAutoSpellCheck   -> False,
    TaggingRules         -> <| "ChatNotebookSettings" -> <| |> |>,
    CellTrayWidgets      -> <|
        "ChatWidget"   -> <| "Visible" -> False |>,
        "ChatFeedback" -> <| "Content" ->
            Cell[ BoxData @ ToBoxes @
                (* The chat data is in the kernel's memory, so there are no buttons while the kernel isn't running. The
                   front end checks that by itself, since asking the kernel would start it again after it was quit: *)
                PaneSelector[
                    {
                        (* This Dynamic can't be the selector of a PaneSelector, which would ignore its options. The checks of two
                           outputs would then trigger each other endlessly: *)
                        "Running" -> With[ { buttons = RawBoxes @ ToBoxes @ $feedbackButtonsV },
                            Dynamic[
                                (* Makes this update after the kernel was restarted, which loses the chat data: *)
                                FE`Evaluate @ FEPrivate`EvaluatorStatus @ FrontEnd`CurrentValue @ Evaluator;
                                Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                                If[ TrueQ @ Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "ChatDataQ", ParentCell @ EvaluationCell[ ] ],
                                    buttons,
                                    Graphics[ ImageSize -> 0 ]
                                ],
                                SynchronousUpdating -> False,
                                TrackedSymbols      :> { }
                            ]
                        ]
                    },
                    Dynamic @ FEPrivate`EvaluatorStatus @ FrontEnd`CurrentValue @ Evaluator,
                    Graphics[ ImageSize -> 0 ],
                    ImageSize -> Automatic
                ],
                "ChatFeedback" ] |>
    |>,
    menuInitializer[ "ChatOutput", LightDarkSwitched[ RGBColor[ "#ECF0F5" ], RGBColor[ "#282C35" ] ] ]
]


(* ::Subsubsection::Closed:: *)
(*ChatOutputCellDingbat*)


Cell[
    StyleData[ "ChatOutputCellDingbat" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ ToBoxes @ Wolfram`Chatbook`UI`MakeChatOutputCellDingbat[ ]
    }
]


(* ::Subsection::Closed:: *)
(*AssistantOutput*)


Cell[
    StyleData[ "AssistantOutput", StyleDefinitions -> StyleData[ "ChatOutput" ] ],
    Background     -> LightDarkSwitched[ RGBColor[ "#EDF2F7" ], RGBColor[ "#3F4856" ] ],
    CellFrameColor -> color @ "Blue_D0DEEC_4F5C6F",
    assistantMenuInitializer[ "AssistantOutput", color @ "Blue_D0DEEC_4F5C6F" ]
]



(* ::Subsection::Closed:: *)
(*AssistantOutputWarning*)


Cell[
    StyleData[ "AssistantOutputWarning", StyleDefinitions -> StyleData[ "AssistantOutput" ] ],
    Background     -> LightDarkSwitched[ RGBColor[ "#FDFAF4" ], RGBColor[ "#4B4A2E" ] ],
    CellFrameColor -> color @ "Orange_F1E7DE_5D5442",
    assistantMenuInitializer[ "AssistantOutput", color @ "Orange_F1E7DE_5D5442" ]
]



(* ::Subsection::Closed:: *)
(*AssistantOutputError*)


Cell[
    StyleData[ "AssistantOutputError", StyleDefinitions -> StyleData[ "AssistantOutput" ] ],
    Background     -> LightDarkSwitched[ RGBColor[ "#FDF4F4" ], RGBColor[ "#733126" ] ],
    CellFrameColor -> color @ "Red_F1DEDE_804840",
    assistantMenuInitializer[ "AssistantOutput", color @ "Red_F1DEDE_804840" ]
]



(* ::Section::Closed:: *)
(*Chat Block Delimiters*)


(* ::Subsection::Closed:: *)
(*ChatBlockDivider*)


(*
    14.2 CoreExtensions: this had inherited from Section which is defined in Default.
    Instead, hard-code what we were inheriting from Default's definition. *)
Cell[
    StyleData[ "ChatBlockDivider" ],
    MenuSortingValue    -> 1546,
    CellFrame           -> { { 0, 0 }, { 0, 8 } },
    CellFrameColor      -> color @ "Gray75_54",
    CellFrameLabels     -> { { TemplateBox[ { }, "ChatDelimiterCellDingbat" ], None }, { None, None } },
    CellFrameMargins    -> 4,
    CellGroupingRules   -> { "SectionGrouping", 30 },
    CellMargins         -> { { 5, 25 }, { 8, 18 } },
    CellTrayWidgets     -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    CounterAssignments  -> { { "ChatInputCount", 0 } },
    CounterIncrements   -> "Section",
    FontColor           -> color @ "Gray20_94",
    FontFamily          -> "Source Sans Pro",
    FontSize            -> 28,
    FontWeight          -> "DemiBold",
    LanguageCategory    -> "NaturalLanguage",
    LineSpacing         -> { 1, 2 },
    PageBreakBelow      -> False,
    ShowCellLabel       -> False,
    StyleKeyMapping     -> { "~" -> "ChatDelimiter", "'" -> "ChatInput" },
    TaggingRules        -> <| "ChatNotebookSettings" -> <| "ChatDelimiter" -> True |> |>
]



(* ::Subsection::Closed:: *)
(*ChatDelimiter*)


Cell[
    StyleData[ "ChatDelimiter" ],
    MenuSortingValue    -> 1547,
    Background          -> LightDarkSwitched[ GrayLevel[ 0.95 ], GrayLevel[ 0.2438 ] ],
    CellElementSpacings -> { "CellMinHeight" -> 6 },
    CellFrameLabels     -> { { TemplateBox[ { }, "ChatDelimiterCellDingbat" ], None }, { None, None } },
    CellFrameMargins    -> { { 20, 20 }, { 2, 2 } },
    CellGroupingRules   -> { "SectionGrouping", 62 },
    CellMargins         -> { { 5, 0 }, { 10, 10 } },
    CellTrayWidgets     -> <| "ChatWidget" -> <| "Visible" -> False |> |>,
    CounterAssignments  -> { { "ChatInputCount", 0 } },
    FontSize            -> 6,
    ShowCellLabel       -> False,
    StyleKeyMapping     -> { "~" -> "ChatBlockDivider", "'" -> "ChatInput", "=" -> "WolframAlphaShort", "*" -> "Item", ">" -> "ExternalLanguageDefault" },
    TaggingRules        -> <| "ChatNotebookSettings" -> <| "ChatDelimiter" -> True |> |>,

    CellEventActions -> {
        "KeyDown" :> Switch[
            CurrentValue[ "EventKey" ],
            "UpArrow"|"LeftArrow", SelectionMove[ EvaluationCell[ ], Before, Cell ],
            "~", (
                NotebookWrite[ EvaluationCell[ ], Cell[ "", "ChatBlockDivider" ], All ];
                SelectionMove[ EvaluationNotebook[ ], Before, CellContents ];
            ),
            "'", (
                NotebookDelete @ Cells[ EvaluationCell[ ], AttachedCell -> True, CellStyle -> "ChatMenu" ];
                NotebookWrite[ EvaluationCell[ ], Cell[ "", "ChatInput" ], All ];
                SelectionMove[ EvaluationNotebook[ ], Before, CellContents ];
            ),
            _, SelectionMove[ EvaluationCell[ ], After, Cell ]
        ]
    },

    Initialization :> NotebookDelete @ Cells[ EvaluationCell[ ], AttachedCell -> True, CellStyle -> "ChatMenu" ]
]



(* ::Subsubsection::Closed:: *)
(*ChatDelimiterCellDingbat*)


Cell[
    StyleData[ "ChatDelimiterCellDingbat" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ ToBoxes @ Wolfram`Chatbook`UI`MakeChatDelimiterCellDingbat[ ]
    }
]



(* ::Section::Closed:: *)
(*Chat Output Formatting*)


(* ::Subsection::Closed:: *)
(*ChatCodeBlock*)


Cell[
    StyleData[ "ChatCodeBlock" ],
    Background -> None
]



(* ::Subsection::Closed:: *)
(*ChatCodeBlockButtonPanel*)


Cell[
    StyleData[ "ChatCodeBlockButtonPanel" ](* ,
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ PanelBox[
            #,
            Appearance   -> $floatingButtonNinePatch,
            ImageMargins -> 0
        ]
    } *)
]



(* ::Subsection::Closed:: *)
(*ChatPreformatted*)


(*
    14.2 CoreExtensions: this had inherited from Program which is defined in Default.
    Instead, hard-code what we were inheriting from Default's definition. *)
Cell[
    StyleData[ "ChatPreformatted" ],
    AutoQuoteCharacters      -> { },
    Background               -> color @ "Gray100_26",
    CellFrame                -> None,
    CellMargins              -> { { 66, 10 }, { 8, 8 } },
    CodeAssistOptions        -> { "AutoDetectHyperlinks" -> False },
    FontFamily               -> Dynamic[ AbsoluteCurrentValue[ { StyleHints, "CodeFont" } ] ],
    FontSize                 -> 13,
    FontWeight               -> "Plain",
    Hyphenation              -> False,
    LanguageCategory         -> "Formula",
    PasteAutoQuoteCharacters -> { },
    ScriptLevel              -> 1,
    ShowStringCharacters     -> True,
    StripStyleOnPaste        -> True
]



(* ::Subsection::Closed:: *)
(*ChatCodeActive*)


Cell[
    StyleData[ "ChatCodeActive", StyleDefinitions -> StyleData[ "Input" ] ],
    CodeAssistOptions -> { "AutoDetectHyperlinks" -> False },
    FontSize          -> 13,
    ShowAutoStyles    -> False
]



(* ::Subsection::Closed:: *)
(*ChatCodeBlockTemplate*)


With[
    {
        frameColor = color @ "Gray93_32",
        bg1        = color @ "Gray100_10",
        bg2        = color @ "Blue_FCFDFF_232A32"
    },

(* The buttons are drawn by the front end and only call the kernel when clicked (see codeBlockButtonBoxes). Cloud
   notebooks use "ChatCodeBlockTemplateCloud" instead (see codeBlockTemplate). *)
{
    chatCodeBlockTemplateCell[ "ChatCodeBlockTemplate", Wolfram`Chatbook`Common`codeBlockButtonBoxes[ "Chatbook" ] ],
    chatCodeBlockTemplateCell[ "ChatCodeBlockTemplateCloud", Wolfram`Chatbook`Common`codeBlockButtonBoxes[ "Cloud" ] ]
} /. chatCodeBlockTemplateCell[ name_, buttons_ ] :>
Cell[
    StyleData[ name ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @
        GridBox[
            {
                {
                    FrameBox[
                        #1,
                        Background   -> bg1,
                        FrameMargins -> { { 10, 10 }, { 6, 6 } },
                        FrameStyle   -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
                        ImageMargins -> { { 0, 0 }, { 0, 8 } },
                        ImageSize    -> { Full, Automatic }
                    ] },
                {
                    FrameBox[
                        buttons,
                        Background   -> bg2,
                        FrameMargins -> { { 7, 2 }, { 2, 2 } },
                        FrameStyle   -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
                        ImageMargins -> { { 0, 0 }, { 8, -1 } }, (* negative margin to barely overlap the frame above *)
                        ImageSize    -> { Full, Automatic }
                    ] }
            },
            DefaultBaseStyle -> "Column",
            GridBoxAlignment -> { "Columns" -> { { Left } } },
            GridBoxItemSize -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
            GridBoxSpacings -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
        ]
    }
]

]


With[
    {
        frameColor = color @ "Gray93_32",
        bg1        = color @ "Gray100_10",
        bg2        = color @ "Blue_FCFDFF_232A32"
    },

Cell[
    StyleData[ "ChatCodeBlockTemplateActive" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @
        GridBox[
            {
                {
                    FrameBox[
                        #1,
                        Background   -> bg1,
                        FrameMargins -> { { 10, 10 }, { 6, 6 } },
                        FrameStyle   -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
                        ImageMargins -> { { 0, 0 }, { 0, 8 } },
                        ImageSize    -> { Full, Automatic }
                    ] },
                {
                    FrameBox[
                        ToBoxes @ Wolfram`Chatbook`Common`floatingButtonGrid[ "Disabled", None ],
                        Background   -> bg2,
                        FrameMargins -> { { 7, 2 }, { 2, 2 } },
                        FrameStyle   -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
                        ImageMargins -> { { 0, 0 }, { 8, -1 } }, (* negative margin to barely overlap the frame above *)
                        ImageSize    -> { Full, Automatic }
                    ] }
            },
            DefaultBaseStyle -> "Column",
            GridBoxAlignment -> { "Columns" -> { { Left } } },
            GridBoxItemSize -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
            GridBoxSpacings -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
        ]
    }
]

]


(* ::Subsection::Closed:: *)
(*ChatCodeInlineTemplate*)


With[
    {
        frameColor = color @ "Gray93_32",
        bg1 =        color @ "Gray100_26"
    },

Cell[
    StyleData[ "ChatCodeInlineTemplate" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ FrameBox[
            #1,
            Background       -> bg1,
            BaselinePosition -> Scaled[ 0.275 ],
            FrameMargins     -> { { 3, 3 }, { 2, 2 } },
            FrameStyle       -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
            ImageMargins     -> { { 0, 0 }, { 0, 0 } },
            BaseStyle        -> { "InlineCode", AutoSpacing -> False, AutoMultiplicationSymbol -> False }
        ]
    }
]

]



(* ::Subsection::Closed:: *)
(*Link*)


Cell[
    StyleData[ "Link" ],
    FontFamily -> "Source Sans Pro",
    FontColor  -> With[
        {
            hover   = LightDarkSwitched[ RGBColor[ "#DA6525" ], RGBColor[ "#FAA685" ] ],
            default = color @ "Blue_0549A6_48AAF2" },
        Dynamic @ If[ CurrentValue[ "MouseOver" ], hover, default ] ]
]



(* ::Subsection::Closed:: *)
(*TextRefLink*)


With[ { fc = color @ "Blue_0549A6_48AAF2" },

Cell[
    StyleData[ "TextRefLink" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function[
            TagBox[
                ButtonBox[
                    StyleBox[ #1, ShowStringCharacters -> True, FontFamily -> "Source Sans Pro" ],
                    BaseStyle      -> {"Link", FontColor -> fc},
                    ButtonData     -> #2,
                    ContentPadding -> False
                ],
                MouseAppearanceTag[ "LinkHand" ]
            ]
        ]
    }
]

]



(* ::Subsection::Closed:: *)
(*InlineFormula*)


Cell[
    StyleData[ "InlineFormula" ],
    AutoSpacing         -> True,
    ButtonBoxOptions    -> { Appearance -> { Automatic, None } },
    FontFamily          -> "Source Sans Pro",
    FontSize            -> 1.0 * Inherited,
    FractionBoxOptions  -> { BaseStyle -> { SpanMaxSize -> Automatic } },
    HyphenationOptions  -> { "HyphenationCharacter" -> "\[Continuation]" },
    LanguageCategory    -> "Formula",
    ScriptLevel         -> 1,
    SingleLetterItalics -> False,
    SpanMaxSize         -> 1,
    StyleMenuListing    -> None,
    GridBoxOptions      -> {
        GridBoxItemSize -> {
            "Columns"        -> { { Automatic } },
            "ColumnsIndexed" -> { },
            "Rows"           -> { { 1.0 } },
            "RowsIndexed"    -> { }
        }
    }
]



(* ::Section::Closed:: *)
(*Chat Menus*)


(* ::Subsection::Closed:: *)
(*ChatMenuButton*)


With[
    {
        frameColor = LightDarkSwitched[ GrayLevel[ 1, 0 ], GrayLevel[ 0.2192, 0 ] ]
    },

Cell[
    StyleData[ "ChatMenuButton" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ TagBox[ ToBoxes @
            Button[
                Wolfram`Chatbook`Common`blueHueButtonAppearance[ Wolfram`Chatbook`Common`chatbookIcon[ "ChatMenuIcon", False ], { 14, 20 } ],
                Quiet @ Needs[ "Wolfram`Chatbook`" -> None ]; Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "OpenChatMenu", #1, EvaluationCell[ ] ],
                Appearance -> $suppressButtonAppearance,
                Evaluator  -> Automatic,
                ImageSize  -> Automatic,
                Method     -> "Preemptive"
            ],
            MouseAppearanceTag[ "LinkHand" ]
        ]
    }
]

]



(* ::Subsection::Closed:: *)
(*ChatMenuItemToolbarIcon*)


Cell[
    StyleData[ "ChatMenuItemToolbarIcon" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function[
            PaneBox[
                DynamicBox @ FEPrivate`FrontEndResource[ "NotebookToolbarExpressions", # ],
                ImageSize       -> { 16, 16 },
                ImageSizeAction -> "ShrinkToFit"
            ]
        ]
    }
]



(* ::Subsection::Closed:: *)
(*ChatMenuItemDelimiter*)


With[
    {
        delimiterColor = color @ "Gray90_35"
    },

Cell[
    StyleData[ "ChatMenuItemDelimiter" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function[
            PaneBox[
                StyleBox[
                    GraphicsBox[
                        {
                            CapForm[ "Round" ],
                            delimiterColor,
                            AbsoluteThickness[ 2 ],
                            LineBox @ { { -1, 0 }, { 1, 0 } }
                        },
                        AspectRatio  -> Full,
                        ImageMargins -> { { 0, 0 }, { 2, 2 } },
                        ImagePadding -> { { 5, 5 }, { 0, 0 } },
                        ImageSize    -> { Full, 2 },
                        PlotRange    -> { { -1, 1 }, { -1, 1 } }
                    ],
                    LineIndent -> 0
                ],
                BaselinePosition -> Baseline,
                FrameMargins     -> 0,
                ImageMargins     -> 0,
                ImageSize        -> Full
            ]
        ]
    }
]

]



(* ::Subsection::Closed:: *)
(*ChatMenuItem*)


With[
    {
        frameHover   = color @ "Gray80_47",
        frameDefault = color @ "Gray98_19",
        bgHover      = color @ "Gray100_26",
        bgDefault    = color @ "Gray98_19"
    },

Cell[
    StyleData[ "ChatMenuItem" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @
            FrameBox[
                TagBox[
                    GridBox[
                        {
                            {
                                #1,
                                TemplateBox[ { 7 }, "Spacer1" ],
                                PaneBox[
                                    StyleBox[ #2, "ChatMenuLabel" ],
                                    FrameMargins     -> 0,
                                    ImageMargins     -> 0,
                                    BaselinePosition -> Baseline,
                                    ImageSize        -> Full
                                ]
                            }
                        },
                        GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
                        AutoDelete       -> False,
                        GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
                        GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
                    ],
                    "Grid"
                ],
                Background       -> Dynamic @ If[ CurrentValue[ "MouseOver" ], bgHover, bgDefault ],
                BaselinePosition -> Baseline,
                FrameMargins     -> { { 5, 2 }, { 2, 2 } },
                FrameStyle       -> Dynamic @ If[ CurrentValue[ "MouseOver" ], frameHover, frameDefault ],
                ImageMargins     -> { { 0, 0 }, { 0, 0 } },
                ImageSize        -> Full,
                RoundingRadius   -> 0
            ]
    }
]

]



(* ::Subsection::Closed:: *)
(*ChatMenuSection*)


With[
    {
        bg = LightDarkSwitched[ GrayLevel[ 0.937 ], GrayLevel[ 0.2314 ] ]
    },

Cell[
    StyleData[ "ChatMenuSection" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @
            FrameBox[
                TagBox[
                    GridBox[
                        {
                            {
                                PaneBox[
                                    StyleBox[ #1, "ChatMenuSectionLabel" ],
                                    FrameMargins     -> 0,
                                    ImageMargins     -> 0,
                                    BaselinePosition -> Baseline,
                                    ImageSize        -> Full
                                ]
                            }
                        },
                        GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
                        AutoDelete       -> False,
                        GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
                        GridBoxSpacings  -> { "Columns" -> { { 0 } }, "Rows" -> { { 0 } } }
                    ],
                    "Grid"
                ],
                Background       -> bg,
                BaselinePosition -> Baseline,
                FrameMargins     -> { { 5, 2 }, { 2, 2 } },
                FrameStyle       -> None,
                ImageMargins     -> { { 0, 0 }, { 0, 0 } },
                ImageSize        -> Full,
                RoundingRadius   -> 0
            ]
    }
]

]



(* ::Subsection::Closed:: *)
(*ChatOutputMenu*)


Cell[
    StyleData[ "ChatOutputMenu" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ chatOutputMenu @ True
    }
]


(* For outputs whose chat data is no longer available (see openChatOutputMenu in Actions.wl): *)
Cell[
    StyleData[ "ChatOutputMenuNoChatObject" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ chatOutputMenu @ False
    }
]



(* ::Subsection::Closed:: *)
(*ChatMenuLabel*)


Cell[
    StyleData[ "ChatMenuLabel" ],
    FontColor       -> color @ "Gray20_94",
    FontFamily      -> "Source Sans Pro",
    FontSize        -> 13,
    FontWeight      -> Plain,
    LineBreakWithin -> False,
    LineIndent      -> 0
]



(* ::Subsection::Closed:: *)
(*ChatMenuSectionLabel*)


Cell[
    StyleData[ "ChatMenuSectionLabel", StyleDefinitions -> StyleData[ "ChatMenuLabel" ] ],
    FontSize  -> 13,
    FontColor -> color @ "Gray35_86"
]



(* ::Section::Closed:: *)
(*Icons*)


makeIconTemplateBoxStyle /@ FileNames[ "*.wl", $iconDirectory ]



(* ::Subsection::Closed:: *)
(*ChatOutputStopButtonWrapper*)


Cell[
    StyleData[ "ChatOutputStopButtonWrapper" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ OverlayBox[
            {
                #1,
                PaneSelectorBox[
                    {
                        False -> " ",
                        True  -> DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatOutputStopButton" ]
                    },
                    Dynamic @ CurrentValue[ "MouseOver" ],
                    ImageSize    -> All,
                    FrameMargins -> 0
                ]
            },
            { 1, 2 },
            2,
            Alignment -> { Right, Top }
        ]
    }
]



(* ::Subsection::Closed:: *)
(*ChatOutputStopButtonProgressWrapper*)


Cell[
    StyleData[ "ChatOutputStopButtonProgressWrapper" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ OverlayBox[
            {
                #1,
                PaneSelectorBox[
                    {
                        False -> PaneBox[
                            (* FIXME: add a white background to progress indicator *)
                            InterpretationBox[
                                DynamicBox @ FEPrivate`FrontEndResource[ "FEExpressions", "NecklaceAnimator" ][ Tiny ],
                                ProgressIndicator[ Appearance -> "Necklace", ImageSize -> Tiny ],
                                BaseStyle -> { "Deploy" }
                            ],
                            ImageSize -> { 33, Automatic },
                            Alignment -> Left
                        ],
                        True -> DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatOutputStopButton" ]
                    },
                    Dynamic @ CurrentValue[ "MouseOver" ],
                    ImageSize    -> All,
                    FrameMargins -> 0
                ]
            },
            { 1, 2 },
            2,
            Alignment -> { Right, Top }
        ]
    }
]



(* ::Subsection::Closed:: *)
(*AssistantIconTabbed*)


Cell[
    StyleData[ "AssistantIconTabbed" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ ToBoxes @ Wolfram`Chatbook`UI`MakeChatOutputCellDingbat[ ]
    }
]


(* ::Section::Closed:: *)
(*Inline Chat Styles*)


(* ::Subsection::Closed:: *)
(*MessageAuthorLabel*)


Cell[
    StyleData[ "MessageAuthorLabel", StyleDefinitions -> StyleData[ "NotebookAssistant`Text" ] ],
    FontSize             -> 14,
    FontWeight           -> "DemiBold",
    ShowStringCharacters -> False
]


(* ::Subsection::Closed:: *)
(*UserMessageLabel*)


Cell[
    StyleData[ "UserMessageLabel" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ PaneBox[
            #,
            BaseStyle    -> { "MessageAuthorLabel" },
            ImageSize    -> { Scaled[ 1 ], Automatic },
            Alignment    -> Right,
            FrameMargins -> { { 0, 11 }, { 0, 0 } }
        ]
    }
]


(* ::Subsection::Closed:: *)
(*AssistantMessageLabel*)


Cell[
    StyleData[ "AssistantMessageLabel" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ PaneBox[
            #,
            BaseStyle    -> { "MessageAuthorLabel" },
            ImageSize    -> { Scaled[ 1 ], Automatic },
            Alignment    -> Left,
            FrameMargins -> { { 11, 0 }, { 0, 0 } }
        ]
    }
]


(* ::Subsection::Closed:: *)
(*UserMessageBox*)


Cell[
    StyleData[ "UserMessageBox" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ PaneBox[
            FrameBox[
                #,
                BaseStyle      -> { "Text", Editable -> False, Selectable -> False },
                Background     -> color @ "Gray100_10",
                FrameMargins   -> { { 8, 15 }, { 8, 8 } },
                FrameStyle     -> color @ "Blue_D4F0FF_344858",
                RoundingRadius -> 10,
                StripOnInput   -> False
            ],
            Alignment -> Right,
            ImageSize -> { Full, Automatic }
        ]
    }
]


(* ::Subsection::Closed:: *)
(*AssistantMessageBox*)


Cell[
    StyleData[ "AssistantMessageBox" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ TagBox[
            assistantMessageBoxFrameChatbook[ # ],
            EventHandlerTag @ {
                "MouseEntered" :>
                    With[ { cell = EvaluationCell[ ] },
                        Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "AttachAssistantMessageButtons", cell ]
                    ],
                Method         -> "Preemptive",
                PassEventsDown -> Automatic,
                PassEventsUp   -> True
            }
        ]
    }
]


Cell[
    StyleData[ "AssistantMessageBoxActive" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ Evaluate @ assistantMessageBoxFrameChatbook[ # ]
    }
]


Cell[
    StyleData[ "FeedbackButtonsHorizontal" ],
    TemplateBoxOptions -> { DisplayFunction -> Function @ Evaluate @ ToBoxes @ $feedbackButtonsH }
]



(* ::Subsection::Closed:: *)
(*InlineItem*)


Cell[
    StyleData[ "InlineItem" ],
    ParagraphIndent -> -10
]



(* ::Subsection::Closed:: *)
(*InlineSubitem*)


Cell[
    StyleData[ "InlineSubitem" ],
    ParagraphIndent -> -16
]



(* ::Subsection::Closed:: *)
(*DropShadowPaneBox*)


Cell[
    StyleData[ "DropShadowPaneBox" ],
    TemplateBoxOptions -> { DisplayFunction -> $dropShadowPaneBox }
]


(* ::Section::Closed:: *)
(*Templates*)


(* ::Subsection::Closed:: *)
(*ChatbookPersona*)


Cell[
	StyleData["ChatbookPersona"],
	TemplateBoxOptions -> {
		DisplayFunction -> (
			NamespaceBox["ChatbookPersonaID",
				DynamicModuleBox[{},
					DynamicBox[ToBoxes @ Wolfram`Chatbook`Common`personaTemplateBoxes[1, #input, #state, #uuid]],
					Initialization :> (
						Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
						Wolfram`Chatbook`$LastInlineReferenceCell = EvaluationCell[ ]
					)
				]
			]&),
		InterpretationFunction -> (InterpretationBox["", "@"<>#input]&)
	}
]


(* ::Subsection::Closed:: *)
(*ChatbookModifier*)


Cell[
	StyleData["ChatbookModifier"],
	TemplateBoxOptions -> {
		DisplayFunction -> (
			NamespaceBox["ChatbookModifierID",
				DynamicModuleBox[{},
					DynamicBox[ToBoxes @ Wolfram`Chatbook`Common`modifierTemplateBoxes[1, #input, #params, #state, #uuid]],
					Initialization :> (
						Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
						Wolfram`Chatbook`$LastInlineReferenceCell = EvaluationCell[ ]
					)
				]
			]&),
		InterpretationFunction -> (InterpretationBox["", "#"<>#input]&)
	}
]


(* ::Subsection::Closed:: *)
(*ChatbookFunction*)


Cell[
	StyleData["ChatbookFunction"],
	TemplateBoxOptions -> {
		DisplayFunction -> (
			NamespaceBox["ChatbookFunctionID",
				DynamicModuleBox[{},
					DynamicBox[ToBoxes @ Wolfram`Chatbook`Common`functionTemplateBoxes[1, #input, #params, #state, #uuid]],
					Initialization :> (
						Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
						Wolfram`Chatbook`$LastInlineReferenceCell = EvaluationCell[ ]
					)
				]
			]&),
		InterpretationFunction -> (InterpretationBox["", "!"<>#input]&)
	}
]


(* ::Subsection::Closed:: *)
(*ChatbookWLTemplate*)


Cell[
	StyleData["ChatbookWLTemplate"],
	TemplateBoxOptions -> {
		DisplayFunction -> (
			NamespaceBox["ChatbookWLTemplateID",
				DynamicModuleBox[{},
					DynamicBox[ToBoxes @ Wolfram`Chatbook`Common`wlTemplateBoxes[1, #input, #state, #uuid]],
					Initialization :> (
						Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
						Wolfram`Chatbook`$LastInlineReferenceCell = EvaluationCell[ ]
					)
				]
			]&),
		InterpretationFunction -> (InterpretationBox["", RowBox[{"\\",#input}]]&)
	}
]


(* ::Section::Closed:: *)
(*Misc Styles*)


(* ::Subsection::Closed:: *)
(*InlineReferenceText*)


(* TODO: unclear if this style is serialized into pre-14.1 chatbooks, so hang on to it, but exclude from CoreExtensions. *)
Cell[
    StyleData[ "InlineReferenceText", StyleDefinitions -> StyleData[ "NotebookAssistant`Text" ] ],
    FontColor -> color @ "Gray20_94" (* only shows up in 14.1 *)
]

Cell[
    StyleData[ "NotebookAssistant`InlineReferenceText", StyleDefinitions -> StyleData[ "NotebookAssistant`Text" ] ],
    FontColor -> color @ "Gray20_94"
]



(* ::Subsection::Closed:: *)
(*ChatExcluded*)


Cell[
    StyleData[ "ChatExcluded" ],
    CellTrayWidgets -> <|
        "ChatWidget"         -> <| "Visible" -> False |>,
        "ChatExcludedWidget" -> <|
            "Type"    -> "Focus",
            "Content" -> Cell[ BoxData @ DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatExcludedWidget" ], "ChatExcludedWidget" ]
        |>
    |>,
    CellBracketOptions  -> { "Color" -> Pink },
    GeneratedCellStyles -> {
        "Message"        -> { "Message" , "MSG", "ChatExcluded" },
        "Graphics"       -> { "Graphics"       , "ChatExcluded" },
        "Output"         -> { "Output"         , "ChatExcluded" },
        "Print"          -> { "Print"          , "ChatExcluded" },
        "PrintTemporary" -> { "PrintTemporary" , "ChatExcluded" }
    }
]



(* ::Subsection::Closed:: *)
(*ChatWidgetButton*)


Cell[
    StyleData[ "ChatWidgetButton" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function[
            Evaluate @ ToBoxes @ Button[
                MouseAppearance[
                    Tooltip[
                        RawBoxes @ DynamicBox @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatWidgetIcon" ],
                        tr["StylesheetChatWidgetButtonTooltip"]
                    ],
                    "LinkHand"
                ],
                With[ { $CellContext`cell = ParentCell @ EvaluationCell[ ] },
                    Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                    Catch[ Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "WidgetSend", $CellContext`cell ], _ ]
                ],
                Appearance -> $suppressButtonAppearance,
                (* The first chat in a kernel can take longer than the preemptive evaluation timeout: *)
                Method     -> "Queued"
            ]
        ]
    }
]



(* ::Subsection::Closed:: *)
(*ChatCounterLabel*)


With[
    {
        fontColor = LightDarkSwitched[ RGBColor[ "#8DB5EC" ], RGBColor[ "#769FDA" ] ]
    },

Cell[
    StyleData["ChatCounterLabel"],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ StyleBox[
            CounterBox["ChatInputCount"],
            FontFamily -> "Source Sans Pro",
            FontSize -> 10,
            FontColor -> fontColor,
            FontWeight -> Plain
        ]
    }
]

]


(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*DiscardedMaterialOpener*)


With[
    {
        bg         = color @ "Blue_F2F7FC_2D3646",
        frameColor = color @ "Blue_E8EEF3_4A545F"
    },

Cell[
    StyleData[ "DiscardedMaterialOpener" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ DynamicModuleBox[
            { Typeset`hover$$ = False, Typeset`open$$ = False },
            PaneSelectorBox[
                {
                    False -> TagBox[
                        GridBox[
                            { { $discardedMaterialLabel } },
                            DefaultBaseStyle -> "Column",
                            GridBoxAlignment -> { "Columns" -> { { Left } } },
                            GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
                            GridBoxSpacings  -> { "Columns" -> { { Automatic } }, "Rows" -> { { 0.25 } } }
                        ],
                        "Column"
                    ],
                    True -> TagBox[
                        GridBox[
                            {
                                { $discardedMaterialLabel },
                                {
                                    FrameBox[
                                        #1,
                                        Background     -> bg,
                                        FrameMargins   -> 10,
                                        FrameStyle     -> frameColor,
                                        ImageSize      -> { Full, Automatic },
                                        RoundingRadius -> 5,
                                        StripOnInput   -> False
                                    ]
                                }
                            },
                            DefaultBaseStyle -> "Column",
                            GridBoxAlignment -> { "Columns" -> { { Left } } },
                            GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
                            GridBoxSpacings  -> { "Columns" -> { { Automatic } }, "Rows" -> { { 0.25 } } }
                        ],
                        "Column"
                    ]
                },
                Dynamic @ Typeset`open$$,
                ImageMargins   -> { { 0, 0 }, { 8, 8 } },
                ImageSize      -> Automatic,
                Alignment      -> Left,
                ContentPadding -> False
            ],
            DynamicModuleValues :> { },
            UnsavedVariables    :> { Typeset`hover$$ }
        ]
    }
]

]


Cell[
    StyleData[ "DiscardedMaterialOpenerIcon" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ GraphicsBox[
            {
                #1,
                Thickness[ 0.090909 ],
                Opacity[ 1.0 ],
                FilledCurveBox[
                    {
                        {
                            { 0, 2, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 },
                            { 0, 1, 0 }
                        }
                    },
                    {
                        {
                            { 8.5, 4.5 },
                            { 6.5, 4.5 },
                            { 6.5, 2.5 },
                            { 4.5, 2.5 },
                            { 4.5, 4.5 },
                            { 2.5, 4.5 },
                            { 2.5, 6.5 },
                            { 4.5, 6.5 },
                            { 4.5, 8.5 },
                            { 6.5, 8.5 },
                            { 6.5, 6.5 },
                            { 8.5, 6.5 }
                        }
                    }
                ]
            },
            AspectRatio      -> Automatic,
            BaselinePosition -> Center -> Center,
            ImageSize        -> { 11.0, 11.0 },
            PlotRange        -> { { 0.0, 11.0 }, { 0.0, 11.0 } }
        ]
    }
]


Cell[
    StyleData[ "DiscardedMaterialCloserIcon" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ GraphicsBox[
            {
                #1,
                Thickness[ 0.090909 ],
                Opacity[ 1.0 ],
                FilledCurveBox[
                    { { { 0, 2, 0 }, { 0, 1, 0 }, { 0, 1, 0 } } },
                    { { { 8.5, 4.5 }, { 2.5, 4.5 }, { 2.5, 6.5 }, { 8.5, 6.5 } } }
                ]
            },
            AspectRatio      -> Automatic,
            BaselinePosition -> Center -> Center,
            ImageSize        -> { 11.0, 11.0 },
            PlotRange        -> { { 0.0, 11.0 }, { 0.0, 11.0 } }
        ]
    }
]



(* ::Subsection::Closed:: *)
(*TextExpressionLink*)


Cell[
    StyleData[ "TextExpressionLink" ],
    TemplateBoxOptions -> {
        DisplayFunction -> Function @ ButtonBox[
            #1,
            Appearance       -> None,
            BaseStyle        -> { "Text", "Hyperlink" },
            ButtonFunction   :> CreateDocument @ BinaryDeserialize @ BaseDecode @ #2,
            DefaultBaseStyle -> { },
            Evaluator        -> Automatic,
            Method           -> "Queued"
        ]
    }
]



(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ChatToolCall*)


(* Tool calls in chat output (see makeToolCallTemplate in Formatting/ToolCalls.wl). The cell only has the arguments:
       "ChatToolCallPending": { iconName, displayName, inputBoxes, data }
       "ChatToolCall":        { iconName, displayName, inputBoxes, outputBoxes, "Finished"|"Cancelled", data }
   The open state is { TaggingRules, "Open" } of the "InlineToolCall" cell, and the Raw tab shows data[ "ToolCall" ].
   Everything the templates evaluate runs in the front end (Evaluator -> None) or its "System" kernel, so they work
   while the main kernel is busy or has quit (only the tool call's own content may need it, see toolCallContent). The
   hover variables only exist while displayed. The parts below use the template's slots (#1, ...), and they're inserted
   into the display functions at the end. *)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)


$toolCallColors = <|
    "Default"  -> LightDarkSwitched[ RGBColor[ 0.404, 0.545, 0.624 ], RGBColor[ 0.545, 0.639, 0.706 ] ],
    "Default2" -> LightDarkSwitched[ RGBColor[ 0.702, 0.784, 0.831 ], RGBColor[ 0.404, 0.478, 0.525 ] ],
    "Hover"    -> LightDarkSwitched[ RGBColor[ 0.537, 0.784, 0.91  ], RGBColor[ 0.702, 0.878, 0.98  ] ],
    "Pressed"  -> LightDarkSwitched[ RGBColor[ 0.38,  0.651, 0.788 ], RGBColor[ 0.545, 0.784, 0.91  ] ]
|>;


(* The color for the mouse state of a row, where `hover` is set by the row's event handler. The `colors` are
   $toolCallColors or $thoughtsColors: *)
toolCallMouseColor[ hover_Symbol, colors_ ] :=
    With[ { h = colors[ "Hover" ], p = colors[ "Pressed" ], d = colors[ "Default" ] },
        Dynamic[ FEPrivate`If[ hover, FEPrivate`If[ CurrentValue[ "MouseButtonTest" ], p, h ], d ], Evaluator -> None ]
    ];


$toolCallOpenQ = Dynamic[ TrueQ @ CurrentValue[ EvaluationCell[ ], { TaggingRules, "Open" } ], Evaluator -> None ];


(* The color is a DynamicBox of its own in the graphics. A DynamicBox around the GraphicsBox doesn't evaluate the
   FEPrivate`If in its primitives (with or without Evaluator -> None), so it was drawn as an invalid directive (black, with
   a "not a graphics primitive or directive" message). The chevron uses the "Default2" color, not the row's FontColor: *)
toolCallChevron[ hover_Symbol, direction_, colors_: $toolCallColors ] :=
    With[
        {
            h = colors[ "Hover" ],
            p = colors[ "Pressed" ],
            d = colors[ "Default2" ],
            line = Replace[ direction, {
                Right -> { { 0, -1 }, { 1, 0 }, { 0, 1 } },
                Down  -> { { -1, 0 }, { 0, -1 }, { 1, 0 } },
                Up    -> { { -1, 0 }, { 0, 1 }, { 1, 0 } }
            } ],
            thickness = If[ direction === Right, 0.6, 0.3 ],
            padding   = If[ direction === Right, { { 3, 2 }, { 1, 1 } }, { { 1, 1 }, { 2, 3 } } ]
        },
        GraphicsBox[
            {
                DynamicBox[
                    FEPrivate`If[ hover, FEPrivate`If[ CurrentValue[ "MouseButtonTest" ], p, h ], d ],
                    Evaluator -> None
                ],
                CapForm[ "Round" ],
                JoinForm[ "Round" ],
                Thickness[ thickness ],
                LineBox[ line ]
            },
            AspectRatio      -> Full,
            ImageSize        -> { 8, 8 },
            ImagePadding     -> padding,
            BaselinePosition -> Center -> Center
        ]
    ];


(* The icon is the "ChatbookExpressions" resource `name`, a function of a color. It takes the row's FontColor, so it
   follows the mouse state: *)
toolCallIconPane[ name_ ] := PaneBox[
    DynamicBox[
        FEPrivate`FrontEndResource[ "ChatbookExpressions", name ][ CurrentValue[ FontColor ] ],
        Evaluator -> None
    ],
    Alignment        -> { Left, Center },
    BaselinePosition -> Scaled[ 0.27 ],
    ContentPadding   -> False,
    FrameMargins     -> { { 0, 0 }, { 0, 0 } },
    ImageMargins     -> { { 0, 2 }, { 2, 2 } },
    ImageSize        -> { 20, 20 },
    ImageSizeAction  -> "ShrinkToFit"
];


$toolCallIconPane = toolCallIconPane @ FEPrivate`StringJoin[ "ToolIconCall", #1 ];


(* Shows the tool call's label, or fills the tool name into a "Used `1`" style template, like trTemplate. The label is
   the cell's { TaggingRules, "Label" }: its forms { in progress, finished } (see toolCallLabels in
   Tools/ToolCallLabels.wl), and `index` is the one to show, or None for the template. Cells from earlier versions don't
   have a label. A default label is a text resource (a FrontEndResource, in a Dynamic in cells from earlier versions),
   which is looked up here, so that one the front end doesn't have (e.g. an older Chatbook opening a newer notebook) shows
   the template instead of $Failed.
   It's evaluated by the "System" kernel, and has no slots (#), since it's part of a template's display function: *)
$toolCallLabelFunction = Function[
    { Typeset`name, Typeset`template, Typeset`index, Typeset`label },
    Style[
        With[
            {
                Typeset`text = If[ IntegerQ @ Typeset`index && MatchQ[ Typeset`label, { _, _ } ],
                    Replace[
                        Typeset`label[[ Typeset`index ]],
                        FEPrivate`FrontEndResource[ Typeset`resource___ ] | Dynamic[ FEPrivate`FrontEndResource[ Typeset`resource___ ], ___ ] :>
                            FrontEndResource[ Typeset`resource ]
                    ],
                    None
                ]
            },
            Which[
                StringQ @ Typeset`text,
                    Style[ Typeset`text, FontWeight -> "Plain" ],
                StringQ @ Typeset`template,
                    Row @ MapIndexed[
                        Function[ { Typeset`s, Typeset`i }, If[ EvenQ @ First @ Typeset`i, Typeset`name, Typeset`s ] ],
                        StringSplit[ Typeset`template, "`", All ]
                    ],
                True,
                    Typeset`name
            ]
        ],
        ShowStringCharacters -> False
    ]
];


(* The display name (#2) is a plain string, which is filled into the label in the "System" kernel. `resource` and
   `index` are held, so they can depend on the template arguments (e.g. the state #5): *)
toolCallLabel // Attributes = { HoldAll };
toolCallLabel[ resource_, index_ ] := With[ { f = $toolCallLabelFunction },
    DynamicBox[
        ToBoxes[
            f[
                Style[ #2, FontWeight -> "Plain" ],
                FrontEndResource[ "ChatbookStrings", resource ],
                index,
                CurrentValue[ EvaluationCell[ ], { TaggingRules, "Label" } ]
            ],
            StandardForm
        ],
        Evaluator      -> "System",
        TrackedSymbols :> { }
    ]
];


$toolCallFinishedLabel = toolCallLabel[
    If[ #5 === "Cancelled", "FormattingToolCancelledTemplate", "FormattingToolUsedTemplate" ],
    If[ #5 === "Cancelled", None, 2 ]
];


(* The items of a row (e.g. chevron, icon and label) in `fontColor`: *)
toolCallRowItems[ items_List, fontColor_ ] := StyleBox[
    GridBox[
        { items },
        GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
        AutoDelete       -> False,
        GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
        GridBoxSpacings  -> { "Columns" -> { Automatic, 0.5, 0.2, { 0.05 } } },
        BaselinePosition -> { 1, 1 }
    ],
    FontColor            -> fontColor,
    FontFamily           -> "Source Sans Pro",
    FontSize             -> 13,
    ShowStringCharacters -> False
];


(* A clickable row that toggles the open state, which is the cell's { TaggingRules, key }: *)
toolCallRow[ hover_Symbol, items_List, colors_: $toolCallColors, key_: "Open" ] := TagBox[
    TagBox[
        ButtonBox[
            toolCallRowItems[ items, toolCallMouseColor[ hover, colors ] ],
            ButtonFunction :> (
                FEPrivate`Set[
                    CurrentValue[ EvaluationCell[ ], { TaggingRules, key } ],
                    FEPrivate`If[ FEPrivate`SameQ[ CurrentValue[ EvaluationCell[ ], { TaggingRules, key } ], True ], False, True ]
                ];
                (* Null result: the front end reports non-Null results as an "unknown packet" when Evaluator -> None *)
                Null
            ),
            Alignment        -> Left,
            Appearance       -> None,
            BaselinePosition -> Baseline,
            Evaluator        -> None,
            Method           -> "Preemptive"
        ],
        MouseAppearanceTag[ "LinkHand" ]
    ],
    EventHandlerTag @ {
        "MouseEntered" :> FEPrivate`Set[ hover, True ],
        "MouseExited"  :> FEPrivate`Set[ hover, False ],
        Method         -> "Preemptive",
        PassEventsDown -> True,
        PassEventsUp   -> True
    }
];


(* The input and output (#3, #4) can have dynamic content that's evaluated in the main kernel (e.g. tooltips, or a
   result's own dynamics). It's updated asynchronously, so opening a tool call doesn't wait for a busy main kernel (e.g.
   while the response streams); the front end only runs it once the chat has finished. Code block buttons are drawn
   without the kernel (see codeBlockButtonBoxes), so they appear right away. Some of the front end's own images, such as
   the "+" of a summary box, can't be updated asynchronously (see $synchronousBoxRule). See also toolCallHeader. *)
toolCallContent[ boxes_ ] := StyleBox[ boxes, DynamicBoxOptions -> { SynchronousUpdating -> False }, StripOnInput -> False ];


$toolCallWidePane = PaneBox[
    PaneBox[
        toolCallContent[ #4 ],
        ImageSize -> Dynamic[
            FEPrivate`If[
                FEPrivate`Greater[ 0.9 * AbsoluteCurrentValue[ { WindowSize, 1 } ], 600 ],
                0.9 * AbsoluteCurrentValue[ { WindowSize, 1 } ],
                600
            ],
            Evaluator -> None
        ]
    ],
    AppearanceElements -> None,
    ImageSize          -> { Scaled[ 1 ], UpTo[ 400 ] },
    Scrollbars         -> Automatic
];


toolCallSectionHeader[ label_String ] := ItemBox[
    PaneBox[ StyleBox[ label, FontSize -> 11 ], FrameMargins -> { { 5, 5 }, { 1, 1 } } ],
    ItemSize   -> Fit,
    Background -> color @ "Gray95_15"
];


toolCallSection[ boxes_ ] := FrameBox[
    boxes,
    Background   -> color @ "Gray100_10",
    FrameMargins -> 5,
    FrameStyle   -> None,
    ImageSize    -> { Scaled[ 1 ], Automatic }
];


(* The Raw tab shows the tool call string from the template's `data` argument. Cells of earlier versions don't have the
   argument, which leaves its slot in place, and have the string in their tagging rules: *)
toolCallRawView[ data_ ] := FrameBox[
    toolCallSection @ Cell[
        BoxData @ PaneBox[
            PaneBox[
                DynamicBox[
                    ToBoxes[
                        Replace[
                            data,
                            {
                                KeyValuePattern[ "ToolCall" -> Typeset`string_ ] :> Typeset`string,
                                _ :> CurrentValue[ EvaluationCell[ ], { TaggingRules, "ToolCall" } ]
                            }
                        ],
                        StandardForm
                    ],
                    Evaluator      -> "System",
                    TrackedSymbols :> { }
                ],
                ImageSize -> Dynamic[
                    FEPrivate`If[
                        FEPrivate`Greater[ 0.9 * AbsoluteCurrentValue[ { WindowSize, 1 } ], 600 ],
                        0.9 * AbsoluteCurrentValue[ { WindowSize, 1 } ],
                        600
                    ],
                    Evaluator -> None
                ]
            ],
            AppearanceElements -> None,
            ImageSize          -> { Scaled[ 1 ], UpTo[ 400 ] },
            Scrollbars         -> Automatic
        ],
        "Text", "RawToolCall",
        Background -> None,
        FontSize   -> 11
    ],
    Background   -> color @ "Gray100_10",
    FrameMargins -> 10,
    FrameStyle   -> None
];


(* The Interpreted tab shows the input (#3) and `output`: the result (#4) of a finished tool call, or a progress
   indicator while the tool is evaluated: *)
toolCallInterpretedView[ output_ ] := FrameBox[
    GridBox[
        {
            { toolCallSectionHeader[ "\"INPUT\"" ] },
            { toolCallSection @ toolCallContent[ #3 ] },
            { toolCallSectionHeader[ "\"OUTPUT\"" ] },
            { toolCallSection @ output }
        },
        DefaultBaseStyle -> "Column",
        GridBoxAlignment -> { "Columns" -> { { Left } } },
        GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } }
    ],
    Background   -> color @ "Gray100_10",
    BaseStyle    -> { Editable -> False },
    FrameMargins -> 10,
    FrameStyle   -> None
];


$toolCallResultView = Cell[
    BoxData @ $toolCallWidePane,
    "Text",
    Background      -> None,
    FrameBoxOptions -> { BaselinePosition -> Automatic },
    LineBreakWithin -> Automatic,
    PaneBoxOptions  -> { BaselinePosition -> Automatic }
];


$toolCallProgress = TagBox[
    DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "PercolateProgressAnimation" ], Evaluator -> None ],
    "ChatbookActiveToolProgress"
];


(* A clickable divider next to the content of an open row, which closes it. The `type` is "Tool" (blue) or "Discarded"
   (gray), as in the images' names (FrontEnd`FileName holds its arguments, so they're joined first): *)
toolCallDivider[ type_String ] := With[
    {
        default = "VerticalDivider" <> type <> "Default.9.png",
        hover   = "VerticalDivider" <> type <> "Hover.9.png",
        pressed = "VerticalDivider" <> type <> "Pressed.9.png"
    },
    ItemBox[
        TagBox[
            ButtonBox[
                "\"\"",
                ButtonFunction :> (
                    FEPrivate`Set[ CurrentValue[ EvaluationCell[ ], { TaggingRules, "Open" } ], False ];
                    Null
                ),
                Appearance -> {
                    "Default" -> FrontEnd`FileName[ { "Chatbook" }, default ],
                    "Hover"   -> FrontEnd`FileName[ { "Chatbook" }, hover ],
                    "Pressed" -> FrontEnd`FileName[ { "Chatbook" }, pressed ]
                },
                Evaluator -> None,
                Method    -> "Preemptive"
            ],
            MouseAppearanceTag[ "LinkHand" ]
        ],
        ItemMargins -> { { 3.5, 0 }, { 0, 0 } }
    ]
];


$toolCallDivider = toolCallDivider[ "Tool" ];


$toolCallGridOptions = Sequence[
    GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { { Baseline } } },
    AutoDelete       -> False,
    GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
    BaselinePosition -> { 1, 1 },
    BaseStyle        -> { ShowStringCharacters -> False }
];


(* A row has its own DynamicModule for its hover variable. The input and output (#3, #4) are outside of it: before the
   front end evaluates a Dynamic in a DynamicModule that needs the main kernel (e.g. the buttons of a code block), it sends
   the module's variables to the main kernel, and it waits for that even when the Dynamic updates asynchronously. *)
toolCallHeader[ items_, colors_: $toolCallColors, key_: "Open" ] := With[ { row = toolCallRow[ Typeset`hover$$, items, colors, key ] },
    DynamicModuleBox[
        { Typeset`hover$$ = False },
        row,
        DynamicModuleValues :> { },
        UnsavedVariables    :> { Typeset`hover$$ }
    ]
];


$toolCallHideLabel = DynamicBox[
    ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingHide" ], StandardForm ],
    Evaluator -> None
];


(* The closed and open views of a tool call, with its `label` (and `progress` while closed). The open view has the Raw
   and Interpreted tabs, where `output` is the output section and `data` is the template's last argument: *)
toolCallClosedView[ label_, progress___ ] := GridBox[
    { { toolCallHeader @ { toolCallChevron[ Typeset`hover$$, Right ], $toolCallIconPane, label, progress } } },
    $toolCallGridOptions
];


toolCallOpenView[ label_, output_, data_ ] := GridBox[
    {
        {
            toolCallHeader @ { toolCallChevron[ Typeset`hover$$, Down ], $toolCallIconPane, label },
            "\[SpanFromLeft]"
        },
        {
            $toolCallDivider,
            TabViewBox[
                { { 1, "\"Raw\"" -> toolCallRawView @ data }, { 2, "\"Interpreted\"" -> toolCallInterpretedView @ output } },
                2,
                ImageSize  -> Automatic,
                LabelStyle -> { FontSize -> 12 }
            ]
        },
        { toolCallHeader @ { toolCallChevron[ Typeset`hover$$, Up ], $toolCallHideLabel }, "\[SpanFromLeft]" }
    },
    $toolCallGridOptions,
    GridBoxSpacings -> { "Columns" -> { { 0.6 } }, "Rows" -> { { 0.5 } } }
];


toolCallDisplayFunction[ closed_, open_ ] := Function @ Evaluate @ StyleBox[
    PaneSelectorBox[
        { False -> closed, True -> open },
        $toolCallOpenQ,
        BaselinePosition -> Baseline,
        DefaultBaseStyle -> "OpenerView",
        ImageMargins     -> 0,
        ImageSize        -> Automatic
    ],
    Deployed     -> False,
    StripOnInput -> False
];


Cell[
    StyleData[ "ChatToolCall" ],
    TemplateBoxOptions -> {
        DisplayFunction -> toolCallDisplayFunction[
            toolCallClosedView @ $toolCallFinishedLabel,
            toolCallOpenView[ $toolCallFinishedLabel, $toolCallResultView, #6 ]
        ]
    }
]


(* A pending tool call has the same views as a finished one, with a progress indicator in the header when it's closed,
   and in place of the output when it's open. The finished tool call keeps the open state. *)
With[ { label = toolCallLabel[ "FormattingToolUsingTemplate", 1 ] },
    Cell[
        StyleData[ "ChatToolCallPending" ],
        TemplateBoxOptions -> {
            DisplayFunction -> toolCallDisplayFunction[
                toolCallClosedView[ label, $toolCallProgress ],
                toolCallOpenView[ label, $toolCallProgress, #4 ]
            ]
        }
    ]
]



(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Thoughts*)


(* Reasoning in chat output (see makeResultCell0 in Formatting/Pipeline.wl) is drawn like a tool call, in gray with a
   brain icon. Finished thoughts are "ThoughtsOpener" cells and streaming thoughts are "StreamingThoughts"
   cells, with these templates:
       "ThoughtsOpener":    { thoughts, label, meta, preview }  finished thoughts: the preview while closed, the duration
                                                                label and thoughts while open
       "EmptyThoughts":     { "", label, meta }                 finished thoughts without any text: only the label
       "StreamingThoughts": { preview }                         thoughts still streaming: the preview and a progress
                                                                indicator; it can't be opened until it's finished
       "ThinkingOpener":    { thoughts, label, ___ }            only in chats saved by earlier versions, which used it for
                                                                think tags that were never closed (e.g. a stopped chat):
                                                                like "ThoughtsOpener", with the label in place of a preview
   The metadata is only used to serialize the cell (see Reasoning.wl). The open state is { TaggingRules, "Open" } of the
   cell, as for tool calls. Rows that can't be opened have a space in place of the chevron, so the icon and label don't
   move when the thoughts are finished. *)


(* The brain inherits the label color. Only the resting chevron has a separate color. *)
$thoughtsColors = <|
    "Default"  -> LightDarkSwitched[ GrayLevel[ 0.5342 ], GrayLevel[ 0.651 ] ],
    "Default2" -> LightDarkSwitched[ GrayLevel[ 0.6728 ], GrayLevel[ 0.5859 ] ],
    "Hover"    -> LightDarkSwitched[ GrayLevel[ 0.749 ], GrayLevel[ 0.8 ] ],
    "Pressed"  -> LightDarkSwitched[ GrayLevel[ 0.537 ], GrayLevel[ 0.667 ] ]
|>;


$thoughtsIconPane = toolCallIconPane[ "ThoughtsIcon" ];


$thoughtsChevronSpace = GraphicsBox[ { }, ImageSize -> { 8, 8 }, BaselinePosition -> Center -> Center ];


$thoughtsContent = FrameBox[
    Cell[ #1, "Text", Background -> None, Editable -> True, FontColor -> color @ "Gray35_86", FontSize -> 12 ],
    Background   -> color @ "Gray100_10",
    FrameMargins -> 10,
    FrameStyle   -> None,
    ImageSize    -> { Scaled[ 1 ], Automatic }
];


thoughtsRowLabel[ label_ ] := StyleBox[ label, FontWeight -> "Plain" ];

(* Keep previews on one line in the sidebar. *)
thoughtsPreviewLabel[ label_ ] := StyleBox[ label, FontWeight -> "Plain", LineBreakWithin -> False ];


(* Keep the streaming progress indicator distinct from the label: *)
$thoughtsProgress = AdjustmentBox[ $toolCallProgress, BoxMargins -> { { 0.7, 0 }, { 0, 0 } } ];


thoughtsClosedView[ label_ ] := GridBox[
    {
        {
            toolCallHeader[
                { toolCallChevron[ Typeset`hover$$, Right, $thoughtsColors ], $thoughtsIconPane, label },
                $thoughtsColors
            ]
        }
    },
    $toolCallGridOptions
];


$thoughtsOpenView = GridBox[
    {
        {
            toolCallHeader[
                { toolCallChevron[ Typeset`hover$$, Down, $thoughtsColors ], $thoughtsIconPane, thoughtsRowLabel[ #2 ] },
                $thoughtsColors
            ],
            "\[SpanFromLeft]"
        },
        { toolCallDivider[ "Discarded" ], $thoughtsContent },
        {
            toolCallHeader[ { toolCallChevron[ Typeset`hover$$, Up, $thoughtsColors ], $toolCallHideLabel }, $thoughtsColors ],
            "\[SpanFromLeft]"
        }
    },
    (* The thoughts are aligned at the top: with the baseline, they were moved down in the sidebar, by about their
       height. This is $toolCallGridOptions with that alignment: *)
    GridBoxAlignment -> { "Columns" -> { { Left } }, "Rows" -> { Baseline, Top, Baseline } },
    AutoDelete       -> False,
    GridBoxItemSize  -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } },
    BaselinePosition -> { 1, 1 },
    BaseStyle        -> { ShowStringCharacters -> False },
    GridBoxSpacings  -> { "Columns" -> { { 0.6 } }, "Rows" -> { { 0.5 } } }
];


(* A row that can't be opened: *)
thoughtsStaticDisplayFunction[ items_List ] := Function @ Evaluate @ StyleBox[
    PaneBox[
        GridBox[ { { toolCallRowItems[ items, $thoughtsColors[ "Default" ] ] } }, $toolCallGridOptions ],
        BaselinePosition -> Baseline,
        DefaultBaseStyle -> "OpenerView",
        ImageMargins     -> 0,
        ImageSize        -> Automatic
    ],
    Deployed     -> False,
    StripOnInput -> False
];


Cell[
    StyleData[ "ThoughtsOpener" ],
    TemplateBoxOptions -> {
        DisplayFunction -> toolCallDisplayFunction[ thoughtsClosedView @ thoughtsPreviewLabel[ #4 ], $thoughtsOpenView ]
    }
]


Cell[
    StyleData[ "EmptyThoughts" ],
    TemplateBoxOptions -> {
        DisplayFunction -> thoughtsStaticDisplayFunction @ { $thoughtsChevronSpace, $thoughtsIconPane, thoughtsRowLabel[ #2 ] }
    }
]


Cell[
    StyleData[ "StreamingThoughts" ],
    TemplateBoxOptions -> {
        DisplayFunction -> thoughtsStaticDisplayFunction @ {
            $thoughtsChevronSpace,
            $thoughtsIconPane,
            thoughtsPreviewLabel[ #1 ],
            $thoughtsProgress
        }
    }
]


Cell[
    StyleData[ "ThinkingOpener" ],
    TemplateBoxOptions -> {
        DisplayFunction -> toolCallDisplayFunction[ thoughtsClosedView @ thoughtsRowLabel[ #2 ], $thoughtsOpenView ]
    }
]



(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ChatWorkGroup*)


(* A run of tool calls, thoughts and discarded material in a chat output is folded into a "ChatWorkGroup" cell (see
   Formatting/WorkGroups.wl). The cell's boxes are a grid of the header and a pane with the content and the Hide row,
   which has no height while the group is closed (see workGroupBoxes). These are boxes of the cell instead of a template,
   so that blocks can be written into the content while the response streams, even while the group is closed: the front
   end doesn't write into a template slot that isn't shown. The header and the Hide row are templates:
       "ChatWorkGroupHeader":       { seconds }         a finished group: "Worked for 7m 23s", or "Worked" when the time
                                                        isn't known (seconds is None)
       "ChatWorkGroupActiveHeader": { start, current }  a group in progress: "Working · 4m 5s · " and the current block
                                                        (its icon and label), where start is the AbsoluteTime when the
                                                        group started
       "ChatWorkGroupHide":         { }                 the last row of an open group
   The open state is { TaggingRules, "WorkGroupOpen" } of the cell. It isn't "Open": inline cells inherit the tagging
   rules that they don't set themselves, so the thoughts in an open group would be open too. The texts are looked up by
   the front end's "System" kernel, with defaults for an older Chatbook that doesn't have them, which also formats the
   times, and keeps the timer of a group in progress running while the main kernel is busy (e.g. evaluating a tool). *)


$workGroupColors  = $thoughtsColors;
$workGroupOpenKey = "WorkGroupOpen";


(* A duration such as "4m 5s" from a number of seconds: *)
$workDurationFunction = Function[
    Typeset`seconds,
    With[ { Typeset`t = Max[ 0, Round @ Typeset`seconds ] },
        With[
            {
                Typeset`spec = Which[
                    Typeset`t < 60,
                        { "FormattingDurationSeconds", { Typeset`t }, "`1`s" },
                    Typeset`t < 3600,
                        { "FormattingDurationMinutes", { Quotient[ Typeset`t, 60 ], Mod[ Typeset`t, 60 ] }, "`1`m `2`s" },
                    True,
                        { "FormattingDurationHours", { Quotient[ Typeset`t, 3600 ], Quotient[ Mod[ Typeset`t, 3600 ], 60 ] }, "`1`h `2`m" }
                ]
            },
            StringReplace[
                Replace[ FrontEndResource[ "ChatbookStrings", Typeset`spec[[ 1 ]] ], Except[ _String ] :> Typeset`spec[[ 3 ]] ],
                "`" ~~ Typeset`i: DigitCharacter.. ~~ "`" :> ToString @ Typeset`spec[[ 2, ToExpression @ Typeset`i ]]
            ]
        ]
    ]
];


(* "Worked for 7m 23s", or "Worked" when the time (#1) isn't known: *)
$workGroupFinishedLabel = With[ { f = $workDurationFunction },
    DynamicBox[
        ToBoxes[
            Style[
                If[ NumberQ[ #1 ],
                    StringReplace[
                        Replace[ FrontEndResource[ "ChatbookStrings", "FormattingWorkedFor" ], Except[ _String ] :> "Worked for `1`" ],
                        "`1`" -> f[ #1 ]
                    ],
                    Replace[ FrontEndResource[ "ChatbookStrings", "FormattingWorked" ], Except[ _String ] :> "Worked" ]
                ],
                FontWeight -> "Plain"
            ],
            StandardForm
        ],
        Evaluator      -> "System",
        TrackedSymbols :> { }
    ]
];


$workGroupSeparator = "\[MediumSpace]\[FilledVerySmallSquare]\[MediumSpace]";


(* "Working · 4m 5s · " followed by the current block (#2), where the time since the start (#1) is updated every second: *)
$workGroupActiveLabel = With[ { f = $workDurationFunction },
    StyleBox[
        RowBox @ {
            DynamicBox[
                ToBoxes[ Replace[ FrontEndResource[ "ChatbookStrings", "FormattingWorking" ], Except[ _String ] :> "Working" ], StandardForm ],
                Evaluator      -> "System",
                TrackedSymbols :> { }
            ],
            $workGroupSeparator,
            DynamicBox[
                ToBoxes[ f[ AbsoluteTime[ ] - #1 ], StandardForm ],
                Evaluator      -> "System",
                TrackedSymbols :> { },
                UpdateInterval -> 1
            ],
            $workGroupSeparator,
            #2
        },
        FontWeight      -> "Plain",
        LineBreakWithin -> False
    ]
];


(* The header's chevron points down while the group is open: *)
$workGroupChevron = PaneSelectorBox[
    {
        True  -> toolCallChevron[ Typeset`hover$$, Down , $workGroupColors ],
        False -> toolCallChevron[ Typeset`hover$$, Right, $workGroupColors ]
    },
    Dynamic[ TrueQ @ CurrentValue[ EvaluationCell[ ], { TaggingRules, "WorkGroupOpen" } ], Evaluator -> None ],
    BaselinePosition -> Baseline,
    ImageSize        -> Automatic
];


workGroupRowDisplayFunction[ items_List ] := Function @ Evaluate @ StyleBox[
    GridBox[ { { toolCallHeader[ items, $workGroupColors, $workGroupOpenKey ] } }, $toolCallGridOptions ],
    Deployed     -> False,
    StripOnInput -> False
];


Cell[
    StyleData[ "ChatWorkGroupHeader" ],
    TemplateBoxOptions -> { DisplayFunction -> workGroupRowDisplayFunction @ { $workGroupChevron, $workGroupFinishedLabel } }
]


Cell[
    StyleData[ "ChatWorkGroupActiveHeader" ],
    TemplateBoxOptions -> {
        DisplayFunction -> workGroupRowDisplayFunction @ { $workGroupChevron, $workGroupActiveLabel, $thoughtsProgress }
    }
]


Cell[
    StyleData[ "ChatWorkGroupHide" ],
    TemplateBoxOptions -> {
        DisplayFunction -> workGroupRowDisplayFunction @ {
            toolCallChevron[ Typeset`hover$$, Up, $workGroupColors ],
            $toolCallHideLabel
        }
    }
]

(* :!CodeAnalysis::EndBlock:: *)



(* ::Section::Closed:: *)
(*Package Footer*)


End[ ];
