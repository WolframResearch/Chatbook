(* ::Package:: *)

(* ::Section::Closed:: *)
(*Package Header*)


BeginPackage[ "Wolfram`ChatbookStylesheetBuilder`" ];

ClearAll[ "`*" ];
ClearAll[ "`Private`*" ];

$ACPStylesheet;
$ChatbookStylesheet;
$WorkspaceStylesheet;
BuildACPStylesheet;
BuildStylesheets;
BuildChatbookStylesheet;
BuildWorkspaceStylesheet;
BuildCoreExtensionsStylesheet;
CompileTemplateData;

Begin[ "`Private`" ];



(* ::Section::Closed:: *)
(*Config*)


$sideChatWidth = 350;

$workspaceDefaultSettings = <|
    "SetCellDingbat" -> False,
    "TabbedOutput"   -> False, (* FIXME: this is temporarily set to False to avoid some bad bugs *)
    "WorkspaceChat"  -> True
|>;


(* ::Subsection::Closed:: *)
(*Paths*)

$inputFileName              = Replace[ $InputFileName, "" :> NotebookFileName[ ] ];
$assetLocation              = FileNameJoin @ { DirectoryName @ $inputFileName, "Resources" };
$iconDirectory              = FileNameJoin @ { $assetLocation, "Icons" };
$ninePatchDirectory         = FileNameJoin @ { $assetLocation, "NinePatchImages" };
$styleDataFile              = FileNameJoin @ { $assetLocation, "Styles.wl" };
$workspaceStyleDataFile     = FileNameJoin @ { $assetLocation, "WorkspaceStyles.wl" };
$acpStyleDataFile           = FileNameJoin @ { $assetLocation, "ACPStyles.wl" };
$sidebarDataFile            = FileNameJoin @ { $assetLocation, "SidebarStyles.wl" };
$pacletDirectory            = FileNameDrop[ $inputFileName, -2 ];
$displayFunctionsFile       = FileNameJoin @ { $pacletDirectory, "Assets", "DisplayFunctions.wxf" };
$coreExtensionsTarget       = FileNameJoin @ { $pacletDirectory, "FrontEnd", "Assets", "Extensions", "CoreExtensions.nb" };
$styleSheetTarget           = FileNameJoin @ { $pacletDirectory, "FrontEnd", "StyleSheets", "Chatbook.nb" };
$floatStyleSheetTarget      = FileNameJoin @ { $pacletDirectory, "FrontEnd", "StyleSheets", "Wolfram", "WorkspaceChat.nb" };
$acpStyleSheetTarget        = FileNameJoin @ { $pacletDirectory, "FrontEnd", "StyleSheets", "Wolfram", "ACPChat.nb" };


(* ::Subsection::Closed:: *)
(*Load Paclet*)


PacletDirectoryLoad @ $pacletDirectory;
Get[ "Wolfram`Chatbook`" ];
Get[ FileNameJoin @ { $pacletDirectory, "Source", "Chatbook", "ColorData.wl" } ];


color = Wolfram`Chatbook`Common`color;


(* ::Section::Closed:: *)
(*Resources*)


(* ::Subsection::Closed:: *)
(*tr*)


tr[ name_?StringQ ] := Dynamic[ FEPrivate`FrontEndResource[ "ChatbookStrings", name ] ]


(* ::Subsection::Closed:: *)
(*$floatingButtonNinePatch*)


$floatingButtonNinePatch = Import @ FileNameJoin @ { $ninePatchDirectory, "FloatingButtonGrid.wxf" };


(* ::Subsection::Closed:: *)
(*Drop Shadows*)

$dropShadowConfig = <|
    "CenterColor"     -> GrayLevel[ 0.95 ],
    "FrameColor"      -> GrayLevel[ 0.85 ],
    "FrameThickness"  -> 1,
    "Offset"          -> { 0, -2 },
    "Radius"          -> 10,
    "ShadowColor"     -> GrayLevel[ 0.5, 0.5 ],
    "ShadowIntensity" -> 0.4
|>;


$dropShadowPaneBox := $dropShadowPaneBox =
    With[ { img = createNinePatch @ $dropShadowConfig },
        Function[
            PaneBox[
                PanelBox[
                    #,
                    Appearance     -> img,
                    ContentPadding -> False,
                    FrameMargins   -> { { 0, 0 }, { 0, 0 } }
                ],
                ImageMargins -> { { 40, 50 }, { 0, 0 } }
            ]
        ]
    ];


(* ::Subsubsection::Closed:: *)
(*createNinePatch*)


createNinePatch[ config_ ] := set9PatchPixels[ createBaseImage @ config, config ];


(* ::Subsubsection::Closed:: *)
(*set9PatchPixels*)


set9PatchPixels[ image_, config: KeyValuePattern[ "Offset" -> { oh_, ov_ } ] ] :=
    Module[ { padded, w, h },
        padded = ImagePad[ image, 1, White ];
        { w, h } = ImageDimensions @ padded;
        toByteImage @ ReplacePixelValue[
            padded,
            {
                { Ceiling[ w / 2 ] - oh, 1 },
                { Ceiling[ w / 2 ] - oh, h },
                { 1, Ceiling[ h / 2 ] - ov },
                { w, Ceiling[ h / 2 ] - ov }
            } -> Black
        ]
    ];


(* ::Subsubsection::Closed:: *)
(*createBaseImage*)


createBaseImage[ config: KeyValuePattern @ { "ShadowColor" -> shadowColor_ } ] :=
    With[ { alpha = createAlphaMask @ config },
        setFramePixels[ SetAlphaChannel[ ConstantImage[ shadowColor, ImageDimensions @ alpha ], alpha ], config ]
    ];


(* ::Subsubsection::Closed:: *)
(*toByteImage*)


toByteImage[ img_ ] := Image[
    NumericArray[ Round @ Clip[ 255 * ImageData @ ColorConvert[ img, "RGB" ], { 0, 255 } ], "UnsignedInteger8" ],
    "Byte",
    ColorSpace      -> "RGB",
    Interleaving    -> True,
    ImageResolution -> 72
];


(* ::Subsubsection::Closed:: *)
(*createAlphaMask*)


createAlphaMask[ config: KeyValuePattern @ { "Radius" -> radius_, "ShadowIntensity" -> shadowIntensity_ } ] :=
    setFramePixels[
        Image[ shadowIntensity * Rescale @ GaussianMatrix @ { radius, 0.4 * radius } ],
        <| config, "FrameColor" -> White, "CenterColor" -> Black |>
    ];


(* ::Subsubsection::Closed:: *)
(*setFramePixels*)


setFramePixels[
    image_,
    KeyValuePattern @ {
        "CenterColor"    -> centerColor_,
        "FrameColor"     -> frameColor_,
        "FrameThickness" -> frameThickness_,
        "Offset"         -> { oh_, ov_ },
        "Radius"         -> radius_
    }
] :=
    With[ { r = radius, ft = frameThickness },
        ReplacePixelValue[
            ReplacePixelValue[
                image,
                { r - ft - oh + 1 ;; r + ft - oh + 1, r - ft - ov + 1 ;; r + ft - ov + 1 } -> frameColor
            ],
            { r - oh + 1, r - ov + 1 } -> centerColor
        ]
    ];


(* ::Subsection::Closed:: *)
(*$suppressButtonAppearance*)


$suppressButtonAppearance = Dynamic @ FEPrivate`FrontEndResource[
    "FEExpressions",
    "SuppressMouseDownNinePatchAppearance"
];



(* ::Subsection::Closed:: *)
(*Icons*)


$iconFiles = FileNames[ "*.wl", $iconDirectory ];
$iconNames = FileBaseName /@ $iconFiles;



(* ::Subsection::Closed:: *)
(*$includedCellWidget*)


$includedCellWidget = Cell[
    BoxData @ ToBoxes @ Dynamic[ $IncludedCellWidget, SingleEvaluation -> True ],
    "ChatIncluded"
];



(* ::Subsection::Closed:: *)
(*makeIconTemplateBoxStyle*)


(* Pre 14.1, Chatbook used styles with TemplateBoxOptions -> {DisplayFunction -> ...} as an icon manifest, called via TemplateBox[{}, name].
    By 14.1, we have access to front end resources.
    However, some TemplateBox cases are serialized in saved notebooks.
    For backwards compatibility we must keep all defined styles, but we can point them at the FE resources instead. *)
makeIconTemplateBoxStyle[ file_ ] := With[ { basename = FileBaseName @ file },
    Cell[ StyleData @ basename, TemplateBoxOptions -> { DisplayFunction -> (DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", basename ] ] &) } ]
]


(* ::Subsection::Closed:: *)
(*$excludeMenuItem*)


$excludeMenuItem = MenuItem[
    "StylesheetContextMenuIncludeExclude",
    KernelExecute[
        With[
            { $CellContext`nbo = InputNotebook[ ] },
            { $CellContext`cells = SelectedCells @ $CellContext`nbo },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "ExclusionToggle", $CellContext`nbo, $CellContext`cells ]
        ]
    ],
    MenuEvaluator -> Automatic,
    Method        -> "Queued"
];



(* ::Subsection::Closed:: *)
(*contextMenu*)


(* Note:
    MenuItem cannot have Dynamic or FEPrivate`FrontEndResource expressions as its first argument.
    Maybe this is a bug, but a workaround is to use ContextMenu -> Dynamic[Function[...][args]].
    The purpose of the Function is to inject resolved versions of FEPrivate`FrontEndResource.
    Said differently, MenuItem can only take a String as its first argument, so we coerce the
    FrontEnd to first resolve the string resources before it tries to resolve the ContextMenu. *)

contextMenu[name_String] := FEPrivate`FrontEndResource[ "ContextMenus", name ]
contextMenu[ a___, name_String, b___ ] := contextMenu[ a, FEPrivate`FrontEndResource[ "ContextMenus", name ], b ];
contextMenu[ a : (_List | _FEPrivate`FrontEndResource).. ] := With[ { slot = Slot },
    Replace[
        Reap @ Module[ { i = 1 },
            Replace[
                FEPrivate`Join[ a ],
                MenuItem[ s_String, rest__ ] :> ( Sow[ FEPrivate`FrontEndResource[ "ChatbookStrings", s ] ]; MenuItem[ slot[ i++ ], rest ] ),
                { 2 }
            ]
        ],
        { menu_FEPrivate`Join, { { resourceStrings__ } } } :> Dynamic[ Function[ menu ][ resourceStrings ] ]
    ]
]


(* ::Subsection::Closed:: *)
(*menuInitializer*)


menuInitializer[ name_String, color_ ] :=
    With[ { attach = Cell[ BoxData @ TemplateBox[ { name, color }, "ChatMenuButton" ], "ChatMenu" ] },
        Initialization :>
            If[ ! TrueQ @ CloudSystem`$CloudNotebooks,
                (* TODO: we need another method for menus in the cloud *)
                With[ { $CellContext`cell = EvaluationCell[ ] },
                    NotebookDelete @ Cells[ $CellContext`cell, AttachedCell -> True, CellStyle -> "ChatMenu" ];
                    AttachCell[
                        $CellContext`cell,
                        attach,
                        { Right, Top },
                        Offset[ { -7, -7 }, { Right, Top } ],
                        { Right, Top }
                    ]
                ]
            ]
    ];



(* ::Subsection::Closed:: *)
(*assistantMenuInitializer*)


assistantMenuInitializer[ name_String, color_ ] :=
    With[
        {
            attach = Cell[
                BoxData @ ToBoxes @ Column[
                    {
                        Tooltip[
                            Button[
                                RawBoxes @ TemplateBox[ { }, "CloseAssistant" ],
                                With[ { $CellContext`cell = EvaluationCell[ ] },
                                    Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                                    Catch[
                                        Symbol[ "Wolfram`Chatbook`ChatbookAction" ][
                                            "DisableAssistance",
                                            $CellContext`cell
                                        ],
                                        _
                                    ]
                                ],
                                Appearance -> $suppressButtonAppearance
                            ],
                            tr[ "StylesheetAssistantMenuInitializerButtonTooltip" ]
                        ],
                        RawBoxes @ TemplateBox[ { name, color }, "ChatMenuButton" ]
                    },
                    Alignment -> Center,
                    Spacings  -> 0
                ],
                "ChatMenu"
            ]
        },
        Initialization :>
            If[ ! TrueQ @ CloudSystem`$CloudNotebooks,
                With[ { $CellContext`cell = EvaluationCell[ ] },
                    NotebookDelete @ Cells[ $CellContext`cell, AttachedCell -> True, CellStyle -> "ChatMenu" ];
                    AttachCell[
                        $CellContext`cell,
                        attach,
                        { Right, Top },
                        Offset[ { -7, -7 }, { Right, Top } ],
                        { Right, Top }
                    ]
                ]
            ]
    ];



$feedbackButtonsV := Column[ { feedbackButton @ True, feedbackButton @ False }, Spacings -> { 0, { 0, 0.25, 0 } } ];
$feedbackButtonsH := Grid[ { { feedbackButton @ True, feedbackButton @ False } }, Spacings -> 0.2 ];

feedbackButton[ True  ] := feedbackButton[ True , "ThumbsUp"   ];
feedbackButton[ False ] := feedbackButton[ False, "ThumbsDown" ];

feedbackButton[ positive: True|False, name_String ] :=
    Button[
        MouseAppearance[
            Tooltip[
                Mouseover[
                    Dynamic[ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", # ] ]&[ name<>"Inactive" ],
                    Dynamic[ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", # ] ]&[ name<>"Active" ]
                ],
                tr[ "StylesheetFeedbackButtonTooltip" ]
            ],
            "LinkHand"
        ],
        With[ { $CellContext`cell = EvaluationCell[ ] },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Catch[ Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "SendFeedback", $CellContext`cell, positive ], _ ]
        ],
        Appearance -> $suppressButtonAppearance
    ];


(* ::Subsection::Closed:: *)
(*$chatOutputMenu*)


makeMenu[ items_List, frameColor_, width_ ] := Pane[
    RawBoxes @ TemplateBox[
        {
            ToBoxes @ Column[ menuItem /@ items, ItemSize -> { Full, 0 }, Spacings -> 0, Alignment -> Left ],
            FrameMargins   -> 3,
            Background     -> color @ "Gray98_19",
            RoundingRadius -> 3,
            FrameStyle     -> Directive[ AbsoluteThickness[ 1 ], frameColor ],
            ImageMargins   -> 0
        },
        "Highlighted"
    ],
    ImageSize -> { width, Automatic }
];

menuItem[ { args__ } ] := menuItem @ args;

menuItem[ Delimiter ] := RawBoxes @ TemplateBox[ { }, "ChatMenuItemDelimiter" ];

menuItem[ label_ :> action_ ] := menuItem[ Graphics[ { }, ImageSize -> 0 ], label, Hold @ action ];

menuItem[ section_ ] := RawBoxes @ TemplateBox[ { ToBoxes @ section }, "ChatMenuSection" ];

menuItem[ name_String, label_, code_ ] :=
    If[ MemberQ[ $iconNames, name ],
        menuItem[ RawBoxes @ TemplateBox[ { }, name ], label, code ],
        menuItem[ RawBoxes @ TemplateBox[ { name }, "ChatMenuItemToolbarIcon" ], label, code ]
    ];

menuItem[ icon_, label_, action_String ] :=
    menuItem[
        icon,
        label,
        Hold @ With[
            { $CellContext`cell = EvaluationCell[ ] },
            { $CellContext`root = ParentCell @ $CellContext`cell },
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ action, $CellContext`root ];
            NotebookDelete @ $CellContext`cell;
        ]
    ];

menuItem[ icon_, label_, None ] :=
    menuItem[
        icon,
        label,
        Hold[
            MessageDialog[ "Not Implemented" ];
            NotebookDelete @ EvaluationCell[ ];
        ]
    ];

menuItem[ icon_, label_, Hold[ code_ ] ] :=
    Button[
        RawBoxes @ TemplateBox[ { ToBoxes @ icon, ToBoxes @ label }, "ChatMenuItem" ],
        code,
        Appearance -> $suppressButtonAppearance,
        Method     -> "Queued",
        Evaluator  -> Automatic
    ];

menuItem[ icon_, label_, code_ ] :=
    RawBoxes @ TemplateBox[ { ToBoxes @ icon, ToBoxes @ label, code }, "ChatMenuItem" ];

$chatOutputMenu := $chatOutputMenu = ToBoxes @ makeMenu[
    {
        (* Icon              , Label                                  , ActionName          *)
        { "DivideCellsIcon"  , tr[ "StylesheetExplodeCellsInPlace" ]  , "ExplodeInPlace"     },
        { "OverflowIcon"     , tr[ "StylesheetExplodeCellsDuplicate" ], "ExplodeDuplicate"   },
        { "HyperlinkCopyIcon", tr[ "StylesheetCopyExplodedCells" ]    , "CopyExplodedCells"  },
        Delimiter,
        { "TypesettingIcon"  , tr[ "StylesheetToggleFormatting" ]     , "ToggleFormatting"   },
        { "InPlaceIcon"      , tr[ "StylesheetCopyChatObject" ]       , "CopyChatObject"     }
    },
    color @ "Gray85_41",
    250
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*DiscardedMaterialOpener*)

discardedMaterialLabelBox[ Dynamic[ hover_ ], Dynamic[ open_ ] ] := TagBox[
    TagBox[
        FrameBox[
            TagBox[
                GridBox[
                    {
                        {
                            TemplateBox[ { }, "DiscardedMaterial" ],
                            "\"Discarded material\"",
                            discardedMaterialLabelIcon[ Dynamic @ hover, Dynamic @ open ]
                        }
                    },
                    GridBoxAlignment -> { "Columns" -> { { Automatic } }, "Rows" -> { { Baseline } } },
                    AutoDelete -> False,
                    GridBoxItemSize -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } }
                ],
                "Grid"
            ],
            Background -> (Dynamic[ FEPrivate`If[ hover, #1, #2 ] ]&[ color @ "Gray100_26", color @ "Blue_F2F7FC_2D3646" ]),
            BaseStyle -> { "Text", "IconizedDefaultName", ShowStringCharacters -> False },
            FrameMargins -> 2,
            FrameStyle -> color @ "Blue_E8EEF3_4A545F",
            RoundingRadius -> 5,
            StripOnInput -> False
        ],
        EventHandlerTag @ {
            "MouseEntered" :> FEPrivate`Set[ hover, True ],
            "MouseExited"  :> FEPrivate`Set[ hover, False ],
            "MouseClicked" :> FEPrivate`Set[ open, FEPrivate`If[ open, False, True ] ],
            PassEventsDown -> True,
            Method         -> "Preemptive",
            PassEventsUp   -> True
        }
    ],
    MouseAppearanceTag[ "LinkHand" ]
];

discardedMaterialLabelIcon[ Dynamic[ hover_ ], Dynamic[ open_ ] ] :=
    With[ { hoverColor = LightDarkSwitched[ RGBColor[ "#58B8FA" ], RGBColor[ "#57A0D8" ] ], defaultColor = color @ "Gray75_54" },
        PaneSelectorBox[
            {
                { True , False } -> TemplateBox[ { hoverColor   }, "DiscardedMaterialOpenerIcon" ],
                { False, False } -> TemplateBox[ { defaultColor }, "DiscardedMaterialOpenerIcon" ],
                { True , True  } -> TemplateBox[ { hoverColor   }, "DiscardedMaterialCloserIcon" ],
                { False, True  } -> TemplateBox[ { defaultColor }, "DiscardedMaterialCloserIcon" ]
            },
            Dynamic[ { hover, open } ]
        ]
    ];


$discardedMaterialLabel = discardedMaterialLabelBox[ Dynamic @ Typeset`hover$$, Dynamic @ Typeset`open$$ ];


(* ::Subsection::Closed:: *)
(*$workspaceChatDockedCells*)


$workspaceChatDockedCells = {
    With[
        {
            background  = color @ "Blue_128ED1_7FC7FB",
            colorCenter = LightDarkSwitched[ RGBColor["#E0F2FC"], RGBColor["#F5F5F5"] ],
            colorEdges  = color @ "Blue_128ED1_7FC7FB"
        },
        Cell[ BoxData @
            ToBoxes @ PaneSelector[
                {
                    True  -> RawBoxes @ DynamicModuleBox[ { Typeset`v$$ = 0 },
                        OverlayBox[
                            {
                                AnimatorBox[ Dynamic[ Typeset`v$$ ], { 0, 1.2 }, AppearanceElements -> { }, ImageSize -> { 1, 1 }, DefaultDuration -> 2.5 ],
                                GraphicsBox[
                                    {
                                        Thickness[1],
                                        LineBox[
                                            Dynamic[ { { -0.2 + Typeset`v$$, 0 }, { -0.1 + Typeset`v$$, 0 }, { Typeset`v$$, 0 } } ],
                                            VertexColors -> { colorEdges, colorCenter, colorEdges }
                                        ]
                                    },
                                    AspectRatio      -> Full,
                                    Background       -> background,
                                    ImageMargins     -> 0,
                                    ImageSize        -> { Scaled[ 1 ], 15 }, (* much taller than it needs to be to compensate for negative CellFrameMargins *)
                                    PlotRange        -> { { 0, 1 }, Automatic },
                                    PlotRangePadding -> None
                                ]
                            }
                        ],
                        DynamicModuleValues :> { }
                    ]
                },
                Dynamic @ AbsoluteCurrentValue[ FrontEnd`EvaluationCell[ ], { TaggingRules, "ProgressIndicator" } ],
                Graphics[ Background -> background, ImageSize -> { 1, 1 } ],
                ImageSize -> Automatic
            ],
            "NotebookAssistant`TopStripe",
            Background       -> background,
            CellFrame        -> False,
            CellFrameMargins -> { { 0, 0 }, { 0, -5 } }, (* negative margins to reduce cell height *)
            CellMargins      -> 0,
            CellSize         -> { Automatic, 12 },
            Evaluator        -> None, (* animation runs entirely in the front end *)
            TaggingRules     -> <| "ProgressIndicator" -> None |>
        ]
    ],
    Cell[
        BoxData @ DynamicBox[
            ToBoxes[
                Needs[ "Wolfram`Chatbook`" -> None ];
                Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "MakeWorkspaceChatDockedCell" ],
                StandardForm
            ],
            DestroyAfterEvaluation -> True
        ],
        CellFrame        -> 0,
        CellFrameMargins -> 0,
        CellMargins      -> { { -1, -5 }, { -1, -1 } },
        Magnification -> Dynamic[ AbsoluteCurrentValue[ FrontEnd`EvaluationNotebook[ ], Magnification ] ]
    ]
};


(* ::Subsection::Closed:: *)
(*Stylesheet Version*)


$stylesheetVersion := $stylesheetVersion = StringJoin[
    PacletObject[ File[ $pacletDirectory ] ][ "Version" ],
    ".",
    ToString @ Round @ AbsoluteTime[ ]
];



(* ::Subsection::Closed:: *)
(*inlineResources*)


inlineResources[ expr_ ] := expr /. {
    HoldPattern @ $defaultChatbookSettings  :> RuleCondition @ $defaultChatbookSettings,
    HoldPattern @ $suppressButtonAppearance :> RuleCondition @ $suppressButtonAppearance,
    HoldPattern @ $discardedMaterialLabel   :> RuleCondition @ $discardedMaterialLabel
};


(* ::Subsection::Closed:: *)
(*other box constructs*)


userMessageBoxFrame = Function[ x, Evaluate @
    PaneBox[
        OverlayBox[
            {
                FrameBox[
                    x,
                    BaseStyle      -> { "Text", Editable -> False, Selectable -> False },
                    Background     -> color @ "Gray100_10",
                    FrameMargins   -> { { 14, 8 }, { 8, 8 } },
                    FrameStyle     -> Directive[ AbsoluteThickness[ 2 ], color @ "Blue_D4F0FF_344858" ],
                    ImageMargins   -> { { 8, 0 }, { 0, 0 } },
                    RoundingRadius -> 8,
                    StripOnInput   -> False
                ],
                DynamicBox[
                    FEPrivate`FrontEndResource[ "ChatbookExpressions", "MessageBoxUserIcon" ],
                    FrameMargins -> { { 0, 0 }, { 0, 13 } },
                    SingleEvaluation -> True
                ]
            },
            All,
            1,
            Alignment -> { Left, Top }
        ],
        Alignment -> Right,
        ImageSize -> { Full, Automatic }
    ]
]


assistantMessageBoxFrameChatbook = Function[ x, Evaluate @
    FrameBox[
        x,
        BaseStyle      -> { "Text", Editable -> False, Selectable -> False },
        Background     -> LightDarkSwitched[ RGBColor[ "#FCFDFF" ], GrayLevel[ 0.2461 ] ],
        FrameMargins   -> { { 15, 8 }, { 8, 8 } },
        FrameStyle     -> LightDarkSwitched[ RGBColor[ "#C9CCD0" ], RGBColor[ "#777B81" ] ],
        ImageSize      -> { Scaled[ 1 ], Automatic },
        RoundingRadius -> 10,
        StripOnInput   -> False
    ]
]

(* The frame of an assistant message, with an icon at its top left: Chatbook's assistant icon, or the agent's logo in
   agent (ACP) windows (Resources/ACPStyles.wl) *)
assistantMessageBoxFrame[ x_ ] := assistantMessageBoxFrame[
    x,
    DynamicBox[
        FEPrivate`FrontEndResource[ "ChatbookExpressions", "MessageBoxAssistantIcon" ],
        FrameMargins -> { { 0, 0 }, { 0, 13 } },
        SingleEvaluation -> True
    ]
];

assistantMessageBoxFrame[ x_, icon_ ] := PaneBox[
    OverlayBox[
        {
            FrameBox[
                x,
                BaseStyle      -> { "Text", Editable -> False, Selectable -> False },
                Background     -> color @ "Blue_F9FDFF_1D1F21",
                FrameMargins   -> { { 14, 8 }, { 8, 8 } },
                FrameStyle     -> Directive[ AbsoluteThickness[ 2 ], color @ "Blue_EBF3F7_37424A" ],
                ImageMargins   -> { { 8, 0 }, { 0, 0 } },
                ImageSize      -> { Scaled[ 1 ], Automatic },
                RoundingRadius -> 8,
                StripOnInput   -> False
            ],
            icon
        },
        All,
        1,
        Alignment -> { Left, Top }
    ],
    Alignment -> Left,
    ImageSize -> { Full, Automatic }
]


assistantMessageBoxEventHandler =
EventHandlerTag @ {
    "MouseEntered" :>
        If[ TrueQ @ $CloudEvaluation,
            Null,
            With[ { cell = EvaluationCell[ ] },
                Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
                Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "AttachAssistantMessageButtons", cell ]
            ]
        ],
    Method         -> "Preemptive",
    PassEventsDown -> Automatic,
    PassEventsUp   -> True
}


chatCodeBlockTemplateButtonFrame = Function[ x, Evaluate @
    FrameBox[
        x,
        Background   -> color @ "Blue_F9FDFF_1D1F21",
        FrameMargins -> { { 7, 2 }, { 2, 2 } },
        FrameStyle   -> Directive[ AbsoluteThickness[ 2 ], color @ "Blue_EBF3F7_37424A" ],
        ImageMargins -> { { 0, 0 }, { 8, -2 } }, (* negative margin to barely overlap the frame above *)
        ImageSize    -> { Full, Automatic }
    ]
]


(* ::Subsection::Closed:: *)
(*$styleDataCells*)


$styleDataCells := inlineResources @ Cases[ Flatten @ ReadList @ $styleDataFile, _Cell ];


$workspaceStyleDataCells := inlineResources @ Cases[ Flatten @ ReadList @ $workspaceStyleDataFile, _Cell ];


$acpStyleDataCells := inlineResources @ Cases[ Flatten @ ReadList @ $acpStyleDataFile, _Cell ];


(* ::Subsection::Closed:: *)
(*$templateBoxDisplayFunctions*)


$templateBoxDisplayFunctions = Association @ Cases[
    $styleDataCells,
    Cell[ StyleData[ name_String ], ___, TemplateBoxOptions -> KeyValuePattern[ DisplayFunction -> func_ ], ___ ] :>
        (name -> func)
];


(* ::Subsection::Closed:: *)
(*Default Settings*)


$defaultChatbookSettings := (
    Needs[ "Wolfram`Chatbook`" -> None ];
    KeyMap[ ToString, Association @ Options @ Wolfram`Chatbook`CreateChatNotebook ]
);



(* ::Section::Closed:: *)
(*$ChatbookStylesheet*)


$ChatbookStylesheet := Notebook[
    Flatten @ {
        Cell @ StyleData[ StyleDefinitions -> "Default.nb" ],
        $styleDataCells
    },
    StyleDefinitions -> "PrivateStylesheetFormatting.nb"
];



(* ::Section::Closed:: *)
(*$WorkspaceStylesheet*)


$WorkspaceStylesheet := Notebook[
    Flatten @ {
        Cell @ StyleData[ StyleDefinitions -> "Chatbook.nb" ],
        $workspaceStyleDataCells
    },
    StyleDefinitions -> "PrivateStylesheetFormatting.nb"
];



(* ::Section::Closed:: *)
(*$ACPStylesheet*)


(* Agent (ACP) windows: inherits WorkspaceChat.nb *)
$ACPStylesheet := Notebook[
    Flatten @ {
        Cell @ StyleData[ StyleDefinitions -> FrontEnd`FileName[ { "Wolfram" }, "WorkspaceChat.nb", CharacterEncoding -> "UTF-8" ] ],
        $acpStyleDataCells
    },
    StyleDefinitions -> "PrivateStylesheetFormatting.nb"
];



(* ::Section::Closed:: *)
(*BuildStylesheets*)


BuildStylesheets[                       ] := BuildStylesheets @ All;
BuildStylesheets[ All | Automatic       ] := BuildStylesheets @ $validStylesheetNames;
BuildStylesheets[ styles: { ___String } ] := AssociationMap[ BuildStylesheets, styles ];
BuildStylesheets[ "Chatbook"            ] := BuildChatbookStylesheet[ ];
BuildStylesheets[ "WorkspaceChat"       ] := BuildWorkspaceStylesheet[ ];
BuildStylesheets[ "ACPChat"             ] := BuildACPStylesheet[ ];
BuildStylesheets[ "CoreExtensions"      ] := BuildCoreExtensionsStylesheet[ ];

BuildStylesheets[ style_String ] := Failure[
    "UnknownStyle",
    <|
        "MessageTemplate"   -> "Unknown style: `1`. Valid styles are `2`.",
        "MessageParameters" -> { style, $validStylesheetNames }
    |>
];

BuildStylesheets[ other___ ] := Failure[
    "InvalidArguments",
    <|
        "MessageTemplate"   -> "Invalid arguments for BuildStylesheets: `1`. Expected a list of style names or All.",
        "MessageParameters" -> { { other } }
    |>
];


(* CoreExtensions reads the sidebar styles from the built WorkspaceChat.nb (Resources/SidebarStyles.wl), so it has
   to be built after it. ACPChat.nb inherits WorkspaceChat.nb by name, so it can be built in any order: *)
$validStylesheetNames = { "Chatbook", "WorkspaceChat", "ACPChat", "CoreExtensions" };

(* ::Section::Closed:: *)
(*BuildChatbookStylesheet*)


fixContexts[ expr_ ] := ResourceFunction[ "ReplaceContext" ][
    expr,
    {
        "Wolfram`ChatbookStylesheetBuilder`"         -> "Wolfram`ChatNB`",
        "Wolfram`ChatbookStylesheetBuilder`Private`" -> "Wolfram`ChatNB`",
        "$CellContext`"                              -> "Wolfram`ChatNB`",
        $Context                                     -> "Wolfram`ChatNB`"
    }
];


BuildChatbookStylesheet[ ] := BuildChatbookStylesheet @ $styleSheetTarget;

BuildChatbookStylesheet[ target_ ] :=
    Block[ { $Context = "Global`", $ContextPath = { "System`", "Global`" } },
        Module[ { exported },
            CompileTemplateData[ ];
            exported = Export[ target, fixContexts @ $ChatbookStylesheet, "NB" ];
            PacletInstall[ "Wolfram/PacletCICD" ];
            Needs[ "Wolfram`PacletCICD`" -> None ];
            SetOptions[
                ResourceFunction[ "SaveReadableNotebook" ],
                "RealAccuracy" -> 10,
                "ExcludedNotebookOptions" -> {
                    ExpressionUUID,
                    FrontEndVersion,
                    WindowMargins,
                    WindowSize
                }
            ];
            Wolfram`PacletCICD`FormatNotebooks @ exported;
            exported
        ]
    ];


(* ::Section::Closed:: *)
(*BuildWorkspaceStylesheet*)


BuildWorkspaceStylesheet[ ] := BuildWorkspaceStylesheet @ $floatStyleSheetTarget;

BuildWorkspaceStylesheet[ target_ ] :=
    Block[ { $Context = "Global`", $ContextPath = { "System`", "Global`" } },
        Module[ { exported },
            exported = Export[ target, fixContexts @ $WorkspaceStylesheet, "NB" ];
            PacletInstall[ "Wolfram/PacletCICD" ];
            Needs[ "Wolfram`PacletCICD`" -> None ];
            SetOptions[
                ResourceFunction[ "SaveReadableNotebook" ],
                "RealAccuracy" -> 10,
                "ExcludedNotebookOptions" -> {
                    ExpressionUUID,
                    FrontEndVersion,
                    WindowMargins,
                    WindowSize
                }
            ];
            Wolfram`PacletCICD`FormatNotebooks @ exported;
            exported
        ]
    ];


(* ::Section::Closed:: *)
(*BuildACPStylesheet*)


BuildACPStylesheet[ ] := BuildACPStylesheet @ $acpStyleSheetTarget;

BuildACPStylesheet[ target_ ] :=
    Block[ { $Context = "Global`", $ContextPath = { "System`", "Global`" } },
        Module[ { exported },
            exported = Export[ target, fixContexts @ $ACPStylesheet, "NB" ];
            PacletInstall[ "Wolfram/PacletCICD" ];
            Needs[ "Wolfram`PacletCICD`" -> None ];
            SetOptions[
                ResourceFunction[ "SaveReadableNotebook" ],
                "RealAccuracy" -> 10,
                "ExcludedNotebookOptions" -> {
                    ExpressionUUID,
                    FrontEndVersion,
                    WindowMargins,
                    WindowSize
                }
            ];
            Wolfram`PacletCICD`FormatNotebooks @ exported;
            exported
        ]
    ];


BuildCoreExtensionsStylesheet[ ] := BuildCoreExtensionsStylesheet @ $coreExtensionsTarget;

revisedCoreExtensions[ ] :=
Module[ { excludedCoreExtensions },
    (* These styles are excluded because they are appended to Core and Core already contains them,
        or we needed to rename and modify the original versions and we want to avoid cluttering Core. *)
    excludedCoreExtensions = Alternatives[
        "InlineFormula",
        "InlineReferenceText",
        "Input",
        "Link",
        "Message",
        "Notebook",
        "Output",
        "Text"
    ];

    Get[$sidebarDataFile];

    Replace[
        DeleteCases[ Flatten @ { $styleDataCells, SidebarCoreExtensionCells[ ] }, Cell[ StyleData[ excludedCoreExtensions, ___ ], ___ ] ],
        Cell[ sd:StyleData[ "ChatInput", ___ ], a___, CellEventActions -> b_List, c___ ] :>
            Cell[ sd, a, CellEventActions -> DeleteCases[ b, _[ "MouseEntered" | "MouseExited", _ ] ], c ],
        1]
]

BuildCoreExtensionsStylesheet[ target_ ] :=
    Block[ { $Context = "Global`", $ContextPath = { "System`", "Global`" } },
        Module[ { exported },
            CompileTemplateData[ ];
            exported =
                Export[
                    target,
                    fixContexts @
                        Notebook[
                            Flatten @ { Cell[ "Chatbook Core.nb Extensions", "Title" ], revisedCoreExtensions[ ] },
                            StyleDefinitions -> "Default.nb" ],
                    "NB" ];
            PacletInstall[ "Wolfram/PacletCICD" ];
            Needs[ "Wolfram`PacletCICD`" -> None ];
            SetOptions[
                ResourceFunction[ "SaveReadableNotebook" ],
                "RealAccuracy" -> 10,
                "ExcludedNotebookOptions" -> {
                    ExpressionUUID,
                    FrontEndVersion,
                    WindowMargins,
                    WindowSize
                }
            ];
            Wolfram`PacletCICD`FormatNotebooks @ exported;
            exported
        ]
    ];


(* ::Section::Closed:: *)
(*CompileTemplateData*)


CompileTemplateData[ ] := Developer`WriteWXFFile[ $displayFunctionsFile, fixContexts @ $templateBoxDisplayFunctions ];


(* ::Section::Closed:: *)
(*Package Footer*)


End[ ];
EndPackage[ ];
