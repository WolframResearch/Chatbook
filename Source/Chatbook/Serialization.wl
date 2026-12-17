BeginPackage[ "Wolfram`Chatbook`Serialization`" ];

(* Avoiding context aliasing due to bug 434990: *)
Needs[ "GeneralUtilities`" -> None ];

GeneralUtilities`SetUsage[ CellToString, "\
CellToString[cell$] serializes a Cell expression as a string for use in chat.\
" ];

Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ErrorUtils`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Initialization*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Config*)
$$delimiterStyle = Alternatives[
    "Delimiter",
    "ExampleDelimiter",
    "GuideDelimiter",
    "GuideDelimiterSubsection",
    "GuideMoreAboutDelimiter",
    "HistoryDelimiter",
    "HowToDelimiter",
    "KeyEventDelimiter",
    "MarkdownDelimiter",
    "MenuNameDelimiter",
    "PageBreak",
    "PageDelimiter",
    "PointerEventDelimiter",
    "RootMoreAboutDelimiter",
    "WeakDivider",
    "WorkflowDelimiter",
    "WorkflowFooterBottomDelimiter",
    "WorkflowFooterDelimiter",
    "WorkflowFooterTopDelimiter",
    "WorkflowGuideDelimiter",
    "WorkflowHeaderDelimiter",
    "WorkflowPlatformDelimiter"
];

$$itemStyle = Alternatives[
    "BulletedText",
    "FeaturedExampleMoreAbout",
    "InterpreterNotes",
    "Item",
    "MonographBulletedText",
    "Notes",
    "WorkflowParenthetical"
];

$$subItemStyle     = "Subitem";
$$subSubItemStyle  = "Subsubitem";
$$docSearchStyle   = "ChatQuery";
$$outputStyle      = "Output"|"Print"|"Echo";
$$noCellLabelStyle = Alternatives[
    "ChatBlockDivider",
    "ChatInput",
    "ChatSystemInput",
    "Message",
    "Section",
    "SideChat",
    "Subsection",
    "Subsubsection",
    "Subsubsubsection",
    "Subsubsubsubsection",
    "Text",
    "Title",
    "Subtitle",
    $$delimiterStyle
];


(* Cell styles that will prevent wrapping BoxData in triple backticks: *)
$$noCodeBlockStyle = Alternatives[
    "AnnotatedInput",
    "AnnotatedOutput",
    "ChatInput",
    "ChatOutput",
    "NotebookAssistant`Sidebar`ChatInput",
    "NotebookAssistant`Sidebar`ChatOutput",
    "DisplayFormula",
    "DisplayFormulaNumbered",
    "ExampleSection",
    "ExampleSubsection",
    "ExampleSubsubsection",
    "FunctionEssay",
    "GuideFunctionsSubsection",
    "MoreAbout",
    "NotebookImage",
    "Notes",
    "Picture",
    "PrimaryExamplesSection",
    "RelatedLinks",
    "TableNotes",
    "Template",
    "Text",
    "TOCChapter",
    "Tutorials",
    "Usage",
    "UsageDescription",
    "UsageInputs"
];

$$noTruncateStyle = Alternatives[
    "AlphabeticalListing"
];

$maxInputFormByteCount       = 2^18;
$maxStandardFormStringLength = 2^15;

(* Default character encoding for strings created from cells *)
$cellCharacterEncoding = "Unicode";

(* Set a max string length for output cells to avoid blowing up token counts *)
$maxOutputCellStringLength        = Automatic;
$defaultMaxOutputCellStringLength = 500;

(* The TotalWidth of InputForm strings, which is the output cell limit in output cells, for a Tabular or a TabView
   larger than $minTotalWidthByteCount and other expressions larger than $maxInputFormByteCount (see inputFormString) *)
$inputFormTotalWidth    = Infinity;
$minTotalWidthByteCount = 2^15;

(* Set an overall max string length for any type of cell *)
$maxCellStringLength        = Automatic;
$defaultMaxCellStringLength = 10000;

(* Set a page width for expressions that need to be serialized as InputForm *)
$cellPageWidth        = 100;
$defaultCellPageWidth = $cellPageWidth;

(* Window width to use when converting cells to multimodal images (Automatic means derive from $cellPageWidth):  *)
$windowWidth        = Automatic;
$defaultWindowWidth = 625;

(* Maximum number of images to include in multimodal messages per cell before switching to a fully rasterized cell: *)
$maxMarkdownBoxes = 5;

(* Maximum number of bytes to include in multimodal messages per cell before switching to a fully rasterized cell: *)
$maxMarkdownImageCellBytes = 10000000;

(* Maximum number of bytes for a single box to be rasterized: *)
$maxBoxSizeForImages = 1000000;

(* Whether to generate a transcript and preview images for Video[...] expressions: *)
$generateVideoPrompt = False;

(* Whether to collect data that can help discover missing definitions *)
$CellToStringDebug = False;

(* Can be redefined locally depending on cell style *)
$showStringCharacters = True;
$inlineCode           = False;
$unescapeWhitespace   = False;

(* Replacement rules that are applied to the cell before serialization: *)
$conversionRules = None;

(* Add spacing around these operators *)
$$spacedInfixOperator = Alternatives[
    "^", "*", "+", "-", "=", "|", "<", ">", "?", "/", ":", "!=", "@*", "^=", "&&", "*=", "-=", "->", "+=", "==", "~~",
    "||", "<=", "<>", ">=", ";;", "/@", "/*", "/=", "/.", "/;", ":=", ":>", "^:=", "=!=", "===", "|->", "<->",
    "//@", "//.", "\[Equal]", "\[GreaterEqual]", "\[LessEqual]", "\[NotEqual]", "\[Function]", "\[Rule]",
    "\[RuleDelayed]", "\[TwoWayRule]"
];

$$unspacedPrefixOperator = Alternatives[
    "-", "+", "--", "++"
];

$delimiterString = "\n\n---\n\n";

(* Characters that should be serialized as long-form representations: *)
$longNameCharacterNames = {
    "AltKey",
    "CommandKey",
    "ControlKey",
    "DeleteKey",
    "EnterKey",
    "EscapeKey",
    "OptionKey",
    "ReturnKey",
    "SpaceKey",
    "SystemEnterKey",
    "TabKey"
};

$longNameCharacterList = ToExpression[ "\"\\[" <> # <> "]\"" & /@ $longNameCharacterNames ];

$longNameCharacters = Thread[ $longNameCharacterList -> ("\\["<>#<>"]" &) /@ $longNameCharacterNames ];
$$longNameCharacter = Alternatives @@ $longNameCharacterList;

$$invisibleCharacter = Alternatives[
    FromCharacterCode[ 8203 ], (* U+200B Zero Width Space *)
    FromCharacterCode[ 62304 ], (* InvisibleSpace *)
    "\[SpanFromLeft]",
    "\[SpanFromAbove]",
    "\[SpanFromBoth]"
];

(* Boxes that probably shouldn't be serialized as TraditionalForm: *)
$$notTraditionalForm = Alternatives[
    Cell[ BoxData[ TemplateBox[ _, "Key1", ___ ], ___ ], ___ ],
    TemplateBox[ _, "PlatformDynamic"|"HyperlinkTemplate", ___ ]
];

(* Characters that should be automatically escaped when they appear in plain text to be valid markdown: *)
$escapedMarkdownCharacters = { "`", "$", "*", "_", "#", "|" };

(* Not included for implementation reasons:
    [] () {} + - . !
*)

(* $leftSelectionIndicator  = "\\["<>"BeginSelection"<>"]";
$rightSelectionIndicator = "\\["<>"EndSelection"<>"]"; *)

$leftSelectionIndicator  = "<selection>";
$rightSelectionIndicator = "</selection>";

(* Determines if each serialized cell is wrapped in <cell ...>...</cell> (see docs/cell-syntax.md) *)
$includeCellXML = False;

(* Determines if the body of a cell is exact (True), lossy markdown (False), or exact for all but generated cells
   (Automatic) *)
$preserveCellBoxes = False;

(* Determines if a graphic in a lossy body is an image link to its boxes, as it is in an exact body. This is set for
   the bodies of cell tags, so that a graphic has one spelling there whatever the content types are. *)
$graphicsLinks = False;

(* Determines if the link of an image, audio or video is in a box: \!\(\*MarkdownImageBox["![label](uri)"]\) (or
   AudioBox, VideoBox). Chats get the links themselves: the chat-only callers (cellToString in ChatMessages.wl, the
   Wolfram|Alpha tool and the notebook tools) set this to False. Public CellToString output and stored RAG data
   (ProcessNotebookForRAG) keep the boxes. *)
$uriBoxWrappers = True;

(* A function that gives the id of a cell tag for a cell (anything but a string means no id). With None, the cells of
   one CellToString call are numbered c1, c2, ... *)
$cellIDFunction = None;
$cellIDCounter  = 0;

(* When this is an association, it collects the boxes that pieces of exact bodies stand for, for each cell that has an
   id: <| id -> <| text -> boxes |> |>. Reading a cell again replaces what was recorded for it. *)
$cellOriginals = None;

(* The id of the cell that is being read, which is its key in $cellOriginals (None for a cell without an id) *)
$cellOriginalsKey = None;

(* An exact body has no length limit unless "MaxCellStringLength" is given *)
$exactBodyLimit = Infinity;

(* Set when the string of the current cell is shortened to fit a length limit *)
$cellTruncated = False;

(* Options longer than this are left out of the options attribute of a cell tag *)
$maxCellOptionLength = 200;

(* Stands for the body of a cell while its decoration is made (see cellToString) *)
$exactBodyMarker = "ExactBodyOfTheCell";

(* Options that are not shown in a cell tag *)
$$hiddenCellOption = ExpressionUUID | CellChangeTimes | CellID | GeneratedCell | CellAutoOverwrite | CellObject;

(* Cells with these styles are made by evaluation, so "PreserveBoxes" -> Automatic leaves their bodies lossy *)
$$generatedCellStyle = "Output" | "Print" | "Echo" | "EchoTiming" | "EchoBefore" | "EchoAfter" | "Message" | "MSG" | $$chatOutputStyle;

(* The start of a cell tag, which no body holds *)
$$cellTagStart = "<" ~~ ("/" | "") ~~ "cell";

(* Whether to include a stack trace for message cells *)
$includeStackTrace = False;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Conversion Rules*)

(* Rules to convert some 2D boxes into an infix form *)
$boxOp = <| SuperscriptBox -> "^", SubscriptBox -> "_" |>;

(* How to choose TemplateBox arguments for serialization *)
$templateBoxRules = <|
    "AssistantMessageBox"          -> First,
    "ConditionalExpression"        -> makeExpressionString,
    "GrayLink"                     -> First,
    "HyperlinkDefault"             -> First,
    "Key0"                         -> First,
    "Key1"                         -> (Riffle[ #, "-" ] &),
    "NotebookAssistantSpeechInput" -> serializeSpeechInput,
    "PlatformDynamic"              -> First,
    "RowDefault"                   -> Identity,
    "TransferFunctionModelFull"    -> makeExpressionString,
    "URLArgument"                  -> First,
    "UserMessageBox"               -> First,

    (* Side bar *)
    "NotebookAssistant`Sidebar`AssistantMessageBox" -> First,
    "NotebookAssistant`Sidebar`UserMessageBox"      -> First,

    (* Color swatches: *)
    "CMYKColorSwatchTemplate"      -> inputFormString @* Lookup[ "color" ],
    "GrayLevelColorSwatchTemplate" -> inputFormString @* Lookup[ "color" ],
    "HueColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ],
    "LABColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ],
    "LCHColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ],
    "LightDarkSwitched"            -> serializeLightDarkSwitched,
    "LightDarkSwitched1"           -> serializeLightDarkSwitched,
    "LUVColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ],
    "RGBColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ],
    "ThemeColor"                   -> serializeThemeColor,
    "ThemeColorBlended"            -> serializeThemeColor,
    "XYZColorSwatchTemplate"       -> inputFormString @* Lookup[ "color" ]
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Patterns*)

$boxOperators = Alternatives @@ Keys @ $boxOp;

$graphicsHeads = Alternatives[
    GraphicsBox,
    RasterBox,
    NamespaceBox,
    Graphics3DBox
];

$$ignoredImportImage = Alternatives[
    FrontEnd`FileName[ { "Documentation", "FooterIcons" }, _ ],
    FrontEnd`FileName[ { "Documentation", "Miscellaneous" }, _ ],
    FrontEnd`FileName[ { "Documentation", "SymbolIcons", _ }, _ ]
];

$$graphicsBox = With[ { ignored = $$ignoredImportImage },
    Alternatives[
        $graphicsHeads[ ___ ],
        TemplateBox[ _, "Legended", ___ ],
        DynamicBox[ FEPrivate`ImportImage @ Except @ ignored, ___ ],
        DynamicBox[ _Charting`iInteractiveTradingChart, ___ ]
    ]
];

(* Serialize the first argument of these and ignore the rest *)
$stringStripHeads = Alternatives[
    ActionMenuBox,
    AdjustmentBox,
    ButtonBox,
    CellGroupData,
    FrameBox,
    ItemBox,
    PaneBox,
    PanelBox,
    RowBox,
    StyleBox,
    TagBox,
    TextData,
    TooltipBox
];

(* CellEvaluationLanguage appears to not be System` at startup, so use this for matching as a precaution *)
$$cellEvaluationLanguage = Alternatives[
    "CellEvaluationLanguage",
    _Symbol? (Function[
        Null,
        AtomQ @ Unevaluated @ # && SymbolName @ Unevaluated @ # === "CellEvaluationLanguage",
        HoldFirst
    ])
];

$$controlBox = HoldPattern @ Alternatives[
    AnimatorBox,
    CheckboxBox,
    ColorSetterBox,
    InputFieldBox,
    ListPickerBox,
    LocatorPaneBox,
    OpenerBox,
    PopupMenuBox,
    RadioButtonBox,
    SetterBox,
    Slider2DBox,
    SliderBox,
    TableViewBox,
    TogglerBox
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Ignored*)
$$ignoredCellStyle = Alternatives[
    "AlphabeticalListingAnchor",
    "AnchorBarGrid",
    "CitationContainerCell",
    "DiscardedMaterial",
    "InlineListingAddButton"
];

$$squarePlusIcon = (FEPrivate`FrontEndResource|FrontEndResource)[
    "FEBitmaps",
    Alternatives[
        "CirclePlusIconBitmap",
        "CirclePlusIconScalable",
        "CompactCloseButtonBitmap",
        "CompactCloseButtonScalable",
        "SquarePlusIconSmall",
        "SquarePlusIconMedium"
    ]
];

$$ifWhich = (If | Which | FEPrivate`If | FEPrivate`Which);

(* Boxes that should be ignored during serialization *)
$$ignoredBox = With[ { icon = $$squarePlusIcon, iw = $$ifWhich, ignored = $$ignoredImportImage },
    Alternatives[
        _PaneSelectorBox,
        StyleBox[ _GraphicsBox, ___, "NewInGraphic", ___ ],
        DynamicBox[ iw[ ___, icon | StyleBox[ icon, ___ ], ___ ], ___ ],
        DynamicBox[ FEPrivate`ImportImage @ ignored, ___ ],

        (* Documentation structures: *)
        DynamicBox[
            ToBoxes @ If[
                MatchQ[ CurrentValue[ EvaluationNotebook[ ], { TaggingRules, "Openers", __ }, ___ ], _ ],
                _,
                _
            ],
            ___
        ]
        ,
        DynamicBox[
            ToBoxes @ If[
                MatchQ[
                    Dynamic[ CurrentValue[ EvaluationNotebook[ ], { TaggingRules, "Openers", __ }, ___ ] ][[ _ ]],
                    _
                ],
                _,
                _
            ],
            ___
        ]
        ,
        TogglerBox[
            Dynamic[ (CurrentValue|FrontEnd`CurrentValue)[ _, { TaggingRules, "ModificationHighlight" }, ___ ], ___ ],
            __
        ]
        ,
        DynamicBox[ ToBoxes @ If[ CurrentValue[ EvaluationCell[ ], "CellGroupOpen" ] =!= Closed, _, _ ], ___ ]
        ,
        ButtonBox[
            __,
            ButtonFunction :> Function[
                CurrentValue[ EvaluationNotebook[ ], { TaggingRules, "AllOptionsTableHighlight" } ] = _
            ],
            ___
        ]
        ,
        DynamicBox[ If[ CurrentValue[ EvaluationNotebook[ ], { TaggingRules, "ShowCitation" } ] === False, _, _ ], ___ ]
        ,
        TemplateBox[ { ___ }, "ExampleJumpLink"|"OptsTableJumpLink", ___ ]
        ,
        Cell[ __, "NotesThumbnails", ___ ]
        ,
        Cell[ __, "TechNoteJumpBox"|"TutorialJumpBox", ___ ]
        ,
        StyleBox[ _, "FormatUsageSeparator", ___ ]
        ,
        Cell[ "\[FilledVerySmallSquare]", ___, "TableRowIcon", ___ ]
        ,
        Cell[ __, $$ignoredCellStyle, ___ ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Templates*)

(* Helper function to define string templates that handle WL (with backticks) *)
codeTemplate[ template_String? StringQ ] := StringTemplate[ template, Delimiters -> "%%" ];
codeTemplate[ template_ ] := template;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Stack Trace for Message Cells*)
$stackTraceTemplate = codeTemplate[ "\
%%String%%
<message_stack_trace>
%%StackTrace%%
</message_stack_trace>
" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Explanation with Search Results*)
$searchQueryTemplate = codeTemplate[ "\
Please explain the following query text to me:
---
%%String%%
---
Try to include information about how this relates to the Wolfram Language if it makes sense to do so.

If there are any relevant search results, feel free to use them in your explanation. Do not include search results \
that are not relevant to the query.

%%SearchResults%%\
" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Wolfram Alpha Input*)
$wolframAlphaInputTemplate = codeTemplate[ "\
\[FreeformPrompt] %%Query%%
(%%Code%%)

" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CellToString*)
CellToString // beginDefinition;

CellToString // Options = {
    "CharacterEncoding"         -> $cellCharacterEncoding,
    "CharacterNormalization"    -> "NFKC", (* FIXME: do this *)
    "ContentTypes"              -> Automatic,
    "ConversionRules"           :> $conversionRules,
    "CurrentSelection"          -> None, (* TODO *)
    "Debug"                     :> $CellToStringDebug,
    "MaxCellStringLength"       -> $maxCellStringLength,
    "MaxOutputCellStringLength" -> $maxOutputCellStringLength,
    "PageWidth"                 -> $cellPageWidth,
    "UnhandledBoxFunction"      -> None,
    "WindowWidth"               -> $windowWidth,
    "IncludeStackTrace"         :> $includeStackTrace,
    "IncludeXML"                :> $includeCellXML,
    "PreserveBoxes"             :> $preserveCellBoxes
};

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
CellToString[ cell_, opts: OptionsPattern[ ] ] :=
    catchMine @ Catch @ Block[
        {
            $cellCharacterEncoding = OptionValue[ "CharacterEncoding" ],
            $CellToStringDebug = TrueQ @ OptionValue[ "Debug" ],
            $unhandledBoxFunction = OptionValue[ "UnhandledBoxFunction" ],
            $includeCellXML = TrueQ @ OptionValue[ "IncludeXML" ],
            $includeStackTrace = TrueQ @ OptionValue[ "IncludeStackTrace" ],
            $preserveCellBoxes = OptionValue[ "PreserveBoxes" ],
            $exactBodyLimit = Ceiling @ toSize[ OptionValue[ "MaxCellStringLength" ], Infinity ],
            $cellIDCounter = 0,
            $cellPageWidth, $windowWidth, $maxCellStringLength, $maxOutputCellStringLength,
            $contentTypes, $multimodalImages
        },
        $cellPageWidth = toSize[ OptionValue @ PageWidth, $defaultCellPageWidth ];
        $windowWidth = toWindowWidth[ OptionValue @ WindowWidth, $cellPageWidth ];

        $maxCellStringLength = Ceiling @ toSize[
            OptionValue[ "MaxCellStringLength" ],
            $defaultMaxCellStringLength
        ];

        If[ $maxCellStringLength <= 0, Throw[ "[Cell Excised]" ] ];

        $maxOutputCellStringLength = Ceiling @ toSize[
            OptionValue[ "MaxOutputCellStringLength" ],
            $defaultMaxOutputCellStringLength
        ];

        $contentTypes = toContentTypes @ OptionValue[ "ContentTypes" ];
        $multimodalImages = MemberQ[ $contentTypes, "Image" ];

        If[ $CellToStringDebug, $fasterCellToStringFailBag = Internal`Bag[ ] ];
        If[ ! StringQ @ $cellCharacterEncoding, $cellCharacterEncoding = "UTF-8" ];
        WithCleanup[
            StringTrim @ Replace[
                cellToString @ applyConversionRules[ cell, OptionValue[ "ConversionRules" ] ],
                (* TODO: give a failure here *)
                Except[ _String? StringQ ] :> ""
            ],
            If[ TrueQ @ $CellToStringDebug && Internal`BagLength @ $fasterCellToStringFailBag > 0,
                Print[ "Unhandled boxes for CellToString: " ];
                Print[ Internal`BagPart[ $fasterCellToStringFailBag, All ] ];
            ]
        ]
    ];
(* :!CodeAnalysis::EndBlock:: *)

CellToString // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*applyConversionRules*)
applyConversionRules // beginDefinition;
applyConversionRules[ cell_, rules_ ] := applyConversionRules[ cell, rules, makeConversionRules @ rules ];
applyConversionRules[ cell_, rules_, None | { } ] := cell;
applyConversionRules[ cell_, rules_, dispatch_Dispatch? DispatchQ ] := ReplaceRepeated[ cell, dispatch ];
applyConversionRules // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeConversionRules*)
makeConversionRules // beginDefinition;
makeConversionRules[ None | { } ] := None;
makeConversionRules[ rules_ ] := makeConversionRules[ rules, Quiet @ Dispatch @ rules ];
makeConversionRules[ rules_, dispatch_Dispatch? DispatchQ ] := makeConversionRules[ rules ] = dispatch;
makeConversionRules[ rules_, other_ ] := (messagePrint[ "InvalidConversionRules", rules ]; None);
makeConversionRules // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toContentTypes*)
toContentTypes // beginDefinition;
(* TODO: determine content types from resolved settings if Automatic *)
toContentTypes[ Automatic ] := { "Text" };
toContentTypes[ type_String ] := toContentTypes @ { type };
toContentTypes[ { a___, Automatic, b___ } ] := toContentTypes @ Flatten @ { a, toContentTypes @ Automatic, b };
toContentTypes[ { types___String } ] := Union @ Replace[ { "Text", types }, "Images" -> "Image", { 1 } ];
toContentTypes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toSize*)
toSize // beginDefinition;
toSize[ size: $$size, default_ ] := size;
toSize[ size_, default: $$size ] := default;
toSize // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toWindowWidth*)
toWindowWidth[ width: $$size, pageWidth_ ] := width;
toWindowWidth[ width_, pageWidth: $$size ] := 6.25 * pageWidth;
toWindowWidth[ ___ ] := $defaultWindowWidth;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*cellToString*)
cellToString // beginDefinition;

(* Argument normalization *)
cellToString[ data: _TextData|_BoxData|_RawData ] := cellToString @ Cell @ data;
cellToString[ string_String? StringQ ] := cellToString @ Cell @ string;
cellToString[ cell_CellObject ] := cellToString @ notebookRead @ cell;

(* Multiple cells to one string *)
cellToString[ Notebook[ cells_List, ___ ] ] := cellsToString @ cells;
cellToString[ Cell @ CellGroupData[ cells_List, _ ] ] := cellsToString @ cells;
cellToString[ nbo_NotebookObject ] := cellToString @ Cells @ nbo;
cellToString[ cells: { __CellObject } ] := cellsToString @ notebookRead @ cells;

(* Wrap the serialized cell in a cell tag: *)
cellToString[ cell_Cell? xmlCellQ ] :=
    cellToXMLString @ cell;

(* Without cell tags, an exact body has the decoration of the default markdown around it (heading mark, bullet, code
   fence, label): that of the cell with a marker as its content (as code, if the cell is code), with the body in the
   place of the marker. *)
cellToString[ cell: Cell[ Except[ _Verbatim ], args___ ] ] /; exactCellQ @ cell :=
    With[
        {
            body   = exactBody @ cell,
            marker = If[ MatchQ[ cell, Cell[ _BoxData, ___, $$plainStringStyle, ___ ] ], BoxData @ $exactBodyMarker, $exactBodyMarker ]
        },
        Block[ { $preserveCellBoxes = False },
            StringReplace[ cellToString @ Cell[ marker, args ], $exactBodyMarker -> body ]
        ]
    ];

(* Drop cell label for some styles *)
cellToString[ Cell[ a__, style: $$noCellLabelStyle, b___, CellLabel -> _, c___ ] ] :=
    cellToString @ Cell[ a, style, b, c ];

(* Include chat input indicator for mixed content *)
cellToString[ cell: Cell[ __, $$chatInputStyle, ___ ] ] /; $chatInputIndicator && StringQ @ $chatIndicatorSymbol :=
    Block[ { $chatInputIndicator = False },
        needsBasePrompt[ "ChatInputIndicator" ];
        $chatIndicatorSymbol <> " " <> cellToString @ cell
    ];

(* Convert delimiters to equivalent markdown *)
cellToString[ Cell[ __, $$delimiterStyle, ___ ] ] := $delimiterString;
cellToString[ Cell[ __, "ExcludedChatDelimiter", ___ ] ] := "";

(* Ignore cells with certain styles *)
cellToString[ Cell[ __, $$ignoredCellStyle, ___ ] ] := "";

(* Styles that should include documentation search *)
cellToString[ Cell[ a__, $$docSearchStyle, b___ ] ] :=
    TemplateApply[
        $searchQueryTemplate,
        <|
            "String" -> cellToString @ DeleteCases[ Cell[ a, b ], CellLabel -> _ ],
            "SearchResults" -> docSearchResultString @ a
        |>
    ];

(* Workflow cells: *)
cellToString[ Cell[ BoxData[ TemplateBox[ { name_String, content_ }, "FileListing", ___ ], ___ ], ___ ] ] :=
    name <> "\n```\n" <> fasterCellToString @ content <> "\n```";

(* Code blocks that show the shebang line of a script as a header put it back in front of the code: *)
cellToString[ Cell[
    BoxData[ GridBox[ { _, { Cell[ BoxData[ boxes_, ___ ], a___ ] } }, ___ ], ___ ],
    ___,
    TaggingRules -> KeyValuePattern[ "ShebangLine" -> line_String ],
    ___
] ] := cellToString @ Cell[ BoxData @ RowBox @ { line, "\n", boxes }, a ];

(* Delimit code blocks with triple backticks *)
cellToString[ cell_Cell? codeBlockQ ] /; ! TrueQ @ $delimitedCodeBlock := Enclose[
    Block[ { $delimitedCodeBlock = True },
        Catch @ Module[ { string, language },
            string = cellToString @ cell;
            If[ ! StringQ @ string, Throw[ "" ] ];
            language = ConfirmBy[ codeBlockLanguage @ cell, StringQ, "Language" ];
            If[ language === "wl",
                needsBasePrompt[ "WolframLanguage" ];
                "```wl\n"<>string<>"\n```",
                "```"<>language<>"\n"<>string<>"\n```"
            ]
        ]
    ],
    throwInternalFailure
];

(* For FilePrint outputs: *)
cellToString[ Cell[ s_String, "Print", ___ ] ] /; ! TrueQ @ $delimitedCodeBlock :=
    "```\n"<>s<>"\n```";

(* Add a cell label for Echo cells. The style is dropped, so $unescapeWhitespace is set here. *)
cellToString[ Cell[ a__, "Echo", b___ ] ] :=
    Block[ { $unescapeWhitespace = True }, cellToString @ Cell[ a, b, CellLabel -> ">>" ] ];

cellToString[ Cell[ a__, "EchoTiming", b___ ] ] :=
    Block[ { $unescapeWhitespace = True }, cellToString @ Cell[ a, b, CellLabel -> "\:231A" ] ];

cellToString[ Cell[
    a__,
    "EchoBefore"|"EchoAfter",
    b___,
    CellDingbat -> Cell @ BoxData @ TemplateBox[
        { StyleBox[ dingbat_, "EchoBeforeDingbat"|"EchoAfterDingbat", ___ ], ___ },
        "HyperlinkDefault",
        ___
    ],
    c___
] ] := Block[ { $unescapeWhitespace = True },
    cellToString @ Cell[
        a, b, c,
        CellLabel -> StringReplace[
            fasterCellToString @ dingbat,
            { "\[RightGuillemet]" -> ">>", "\[LeftGuillemet]" -> "<<" }
        ]
    ]
];

(* Prepend cell label to the cell string *)
cellToString[ Cell[ a__, CellLabel -> label_String, b___ ] ] :=
    With[ { str = cellToString @ Cell[ a, b ] },
        (
            needsBasePrompt[ "CellLabels" ];
            If[ StringContainsQ[ str, "\n" ],
                label<>"\n"<>str,
                label<>" "<>str
            ]
        ) /; StringQ @ str
    ];

(* Item styles *)
cellToString[ Cell[ a__, $$itemStyle, b___ ] ] :=
    With[ { str = cellToString @ Cell[ a, "Text", b ] },
        If[ StringTrim @ str === "", "", "* "<>str ] /; StringQ @ str
    ];

cellToString[ Cell[ a__, $$subItemStyle, b___ ] ] :=
    With[ { str = cellToString @ Cell[ a, "Text", b ] },
        If[ StringTrim @ str === "", "", "\t* "<>str ] /; StringQ @ str
    ];

cellToString[ Cell[ a__, $$subSubItemStyle, b___ ] ] :=
    With[ { str = cellToString @ Cell[ a, "Text", b ] },
        If[ StringTrim @ str === "", "", "\t\t* "<>str ] /; StringQ @ str
    ];

(* Cells showing raw data (ctrl-shift-e) *)
cellToString[ Cell[ RawData[ str_String ], ___ ] ] :=
    Catch @ Module[ { held },
        If[ ! TrueQ[ $WorkspaceChat || $SidebarChat ], needsBasePrompt[ "Notebooks" ]; Throw @ str ];
        held = Quiet @ ToExpression[ str, InputForm, HoldComplete ];
        If[ MatchQ[ held, HoldComplete[ _Cell ] ],
            cellToString @@ held,
            needsBasePrompt[ "Notebooks" ]; str
        ]
    ];

(* Raw output form: *)
cellToString[ Cell[ OutputFormData[ output_String, ___ ], ___ ] ] :=
    output;

(* StyleData cells: *)
cellToString[ cell: Cell[ _StyleData, ___ ] ] :=
    inputFormString @ cell;

(* Include a stack trace for message cells when available *)
cellToString[ Cell[ a__, "Message"|"MSG", b___ ] ] :=
    Module[ { string, stacks, stack, stackString },
        { string, stacks } = Reap[ cellToString0 @ Cell[ a, b ], $messageStack ];
        stack = First[ First[ stacks, $Failed ], $Failed ];
        If[ MatchQ[ stack, { (_HoldForm|_HoldCompleteForm).. } ] && Length @ stack >= 3
            ,
            stackString = StringRiffle[
                Cases[ stack, (HoldForm|HoldCompleteForm)[ expr_ ] :> stackFrameString @ expr ],
                "\n"
            ];

            needsBasePrompt[ "MessageStackTrace" ];
            TemplateApply[
                $stackTraceTemplate,
                <| "String" -> string, "StackTrace" -> stackString |>
            ]
            ,
            string
        ]
    ];

(* External language cells get converted to a code block with the corresponding language specifier  *)
cellToString[ Cell[ code_, "ExternalLanguage", ___, $$cellEvaluationLanguage -> lang_String, ___ ] ] :=
    Block[ { $escapeMarkdown = False },
        needsBasePrompt[ "ExternalLanguageCells" ];
        "```" <> lang <> "\n" <> cellToString0 @ code <> "\n```"
    ];

(* Styles that should not be truncated *)
cellToString[ cell: Cell[ __, $$noTruncateStyle, ___ ] ] /; ! TrueQ @ $truncatingOutput :=
    Block[
        {
            $truncatingOutput          = True,
            truncateString             = # &,
            $maxCellStringLength       = Infinity,
            $maxOutputCellStringLength = Infinity
        },
        cellToString @ cell
    ];

(* Output styles that should be truncated *)
cellToString[ cell: Cell[ __, $$outputStyle, ___ ] ] /; ! TrueQ @ $truncatingOutput :=
    Block[
        {
            $truncatingOutput    = True,
            $inputFormTotalWidth = outputTotalWidth @ $maxOutputCellStringLength
        },
        truncateString @ cellToString @ cell
    ];

(* Don't escape markdown characters for ChatOutput cells, since a plain string means formatting was toggled off *)
cellToString[ cell: Cell[ _String, "ChatOutput", ___ ] ] := Block[ { $escapeMarkdown = False }, cellToString0 @ cell ];

(* Otherwise escape markdown characters normally as needed *)
cellToString[ cell: Cell[ _TextData|_String, ___ ] ] := Block[ { $escapeMarkdown = True }, cellToString0 @ cell ];
cellToString[ cell_ ] := Block[ { $escapeMarkdown = False }, cellToString0 @ cell ];

(* Annotated input cells from workflow pages *)
cellToString[ cell: Cell[ __, "AnnotatedInput", ___ ] ] :=
    Module[ { items, cells },
        items = Cases[ cell, StyleBox[ _, "CellLabel"|"Input"|"Output", ___ ], Infinity ];
        cells = regroupAnnotationItems @ items;
        cellsToString @ cells /; MatchQ[ cells, { __Cell } ]
    ];

(* Rasterize entire cell if it contains enough graphics boxes (in a cell tag each of them is an image link) *)
cellToString[ cell: Cell[ _, Except[ "Input"|"Code"|$$chatInputStyle|$$chatOutputStyle ], ___ ] ] /;
    ! TrueQ @ $graphicsLinks && rasterWholeCellQ @ cell :=
        MakeExpressionURI[ "cell image", RawBoxes @ StyleBox[ cell, "GraphicsRawBoxes" ] ];

cellToString[ cell: Cell[ _, "Picture", ___ ] ] /; $multimodalImages :=
        MakeExpressionURI[ "cell image", RawBoxes @ StyleBox[ cell, "GraphicsRawBoxes" ] ];

cellToString[ other_ ] :=
    cellToString0 @ other;

cellToString // endDefinition;

(* Recursive serialization of the cell content *)
cellToString0[ cell0_ ] :=
    With[
        { cell = fixCloudCell @ cell0 },
        { string = truncateString[ fasterCellToString @ cell, $maxCellStringLength ] },
        If[ StringQ @ string,
            string,
            slowCellToString @ cell
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellsToString*)
cellsToString // SetFallthroughError;

(* Cell tags keep the cells apart, and an exact body can hold any text, so nothing is merged or cleaned up: *)
cellsToString[ cells_List ] /; $includeCellXML :=
    StringRiffle[ Select[ cellToString /@ cells, StringQ ], "\n\n" ];

cellsToString[ { a___, b: Cell[ _, "UsageInputs", ___ ], c: Cell[ _, "UsageDescription", ___ ], d___ } ] :=
    StringRiffle[
        DeleteCases[
            {
                cellsToString @ { a },
                cellToString @ b <> "\n" <> cellToString @ c,
                cellsToString @ { d }
            },
            ""
        ],
        "\n\n"
    ];

cellsToString[ cells_List ] :=
    With[ { strings = cellToString /@ cells },
        StringReplace[
            StringReplace[
                StringRiffle[ Select[ strings, StringQ ], "\n\n" ],
                {
                    "```wl"~~WhitespaceCharacter...~~"```" -> "",
                    "```\n\n```wl" -> "",
                    "```\n\n```" -> ""
                }
            ],
            "\n\n" ~~ Longest[ "\n".. ] -> "\n\n"
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*rasterWholeCellQ*)
rasterWholeCellQ // beginDefinition;

rasterWholeCellQ[ $$ignoredBox ] := False;

rasterWholeCellQ[ Cell[ _, "GuideTitle", ___ ] ] := False;

rasterWholeCellQ[ cell_Cell ] := Enclose[
    Module[ { maxBoxCount, boxes, count },
        maxBoxCount = ConfirmMatch[ $maxMarkdownBoxes, _Integer? Positive, "MaxMarkdownBoxes" ];
        boxes = Cases[ cell, $$graphicsBox, Infinity ];
        count = Length @ boxes;
        Which[
            count > maxBoxCount, True,
            count > 0 && ByteCount @ boxes > $maxMarkdownImageCellBytes, True,
            True, False
        ]
    ],
    throwInternalFailure
];

rasterWholeCellQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*xmlCellQ*)
xmlCellQ // beginDefinition;
(* Selection markers that are inserted between cells (see insertSelectionIndicator) stay lines of their own: *)
xmlCellQ[ Cell[ _Verbatim, ___ ] ] := False;
xmlCellQ[ _Cell ] := TrueQ @ $includeCellXML;
xmlCellQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellToXMLString*)
cellToXMLString // beginDefinition;

(* The tag and its body are described in docs/cell-syntax.md: *)
cellToXMLString[ cell_Cell ] := Enclose[
    Block[ { $cellTruncated = False, $cellOriginalsKey },
        Module[ { id, body },
            id = If[ $cellIDFunction === None, "c" <> ToString[ ++$cellIDCounter ], $cellIDFunction @ cell ];
            $cellOriginalsKey = If[ StringQ @ id, id, None ];
            If[ StringQ @ id && AssociationQ @ $cellOriginals, KeyDropFrom[ $cellOriginals, id ] ];
            body = ConfirmBy[ cellTagBody @ cell, StringQ, "Body" ];
            "<cell" <> cellTagAttributes[ cell, id, $cellTruncated ] <> ">\n" <> body <> "\n</cell>"
        ]
    ],
    throwInternalFailure
];

cellToXMLString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellTagAttributes*)
cellTagAttributes // beginDefinition;

cellTagAttributes[ cell_Cell, id_, truncated_ ] :=
    Module[ { attributes },
        attributes = <|
            "id" -> id,
            cellAttributes @ cell,
            "truncated" -> If[ TrueQ @ truncated, "true", "" ]
        |>;
        (* An attribute without a value is left out: *)
        StringJoin @ KeyValueMap[
            { " ", #1, "='", StringReplace[ #2, $xmlAttributeEscapes ], "'" } &,
            Select[ attributes, StringQ @ # && # =!= "" & ]
        ]
    ];

cellTagAttributes // endDefinition;

$xmlAttributeEscapes = { "&" -> "&amp;", "'" -> "&apos;", "<" -> "&lt;", "\n" -> "&#10;" };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cellAttributes*)
cellAttributes // beginDefinition;

(* What the tag of a cell says about its styles and options ("" for nothing). cellsFromString uses it to tell what
   an attribute of a tag stands for: *)
cellAttributes[ Cell[ _, args___ ] ] :=
    With[ { options = withoutDiffOptions @ Cases[ { args }, _Rule | _RuleDelayed ] },
        <|
            "style"     -> StringRiffle[ Cases[ { args }, _String ], ", " ],
            "CellLabel" -> FirstCase[ options, (CellLabel -> label_String) :> label, "" ],
            "CellTags"  -> StringRiffle[ Flatten @ Cases[ options, (CellTags -> tags: $$joinedTags) :> tags ], "," ],
            "options"   -> StringRiffle[ cellOptionStrings @ options, ", " ]
        |>
    ];

cellAttributes // endDefinition;

(* Tags that can be joined with commas. Other values of CellTags are shown with the options: *)
$$joinedTag  = _String? (StringMatchQ[ Except[ "," ].. ]);
$$joinedTags = $$joinedTag | { $$joinedTag.. };

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*withoutDiffOptions*)
withoutDiffOptions // beginDefinition;

(* A cell of a notebook that shows the changes of a notebook comparison (CellDiff, see "Showing the Edits" in
   docs/notebook-tools.md) has the comparison's tags, and options whose names start with CellDiff (the symbols need
   not be System symbols in this kernel). They are not the user's, so the tag of the cell does not show them.
   Not handled: the CellFrame of a cell that the comparison shows whole behind a colored frame. *)
withoutDiffOptions[ options_List ] := Replace[
    DeleteCases[ options, _[ name_Symbol /; StringStartsQ[ SymbolName @ Unevaluated @ name, "CellDiff" ], _ ] ],
    (CellTags -> tags_) /; ! FreeQ[ tags, $$diffCellTag ] :>
        Replace[ DeleteCases[ Flatten @ { tags }, $$diffCellTag ], { { } -> Nothing, kept_ :> (CellTags -> kept) } ],
    { 1 }
];

withoutDiffOptions // endDefinition;

$$diffCellTag = "NotebookDiff" | "NotebookDiffDeleted" | "NotebookDiffInserted";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*cellOptionStrings*)
cellOptionStrings // beginDefinition;

(* LeafCount is checked first, since it is a lower bound of the length that needs no string: *)
cellOptionStrings[ options_List ] := Select[
    inputFormLine /@ Select[
        DeleteCases[
            options,
            (Rule|RuleDelayed)[ $$hiddenCellOption, _ ] | (CellLabel -> _String) | (CellTags -> $$joinedTags)
        ],
        LeafCount @ # <= $maxCellOptionLength &
    ],
    StringLength @ # <= $maxCellOptionLength &
];

cellOptionStrings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellTagBody*)
cellTagBody // beginDefinition;

cellTagBody[ Cell[ __, $$delimiterStyle, ___ ] ] :=
    "";

cellTagBody[ cell_Cell ] /; exactCellQ @ cell :=
    truncateString[ exactBody @ cell, $exactBodyLimit ];

(* A cell tag in the text of a lossy body (e.g. in a chat output) is escaped, so that a body never holds one: *)
cellTagBody[ cell_Cell ] :=
    StringReplace[ lossyBody @ cell, tag: $$cellTagStart :> "&lt;" <> StringDrop[ tag, 1 ], IgnoreCase -> True ];

cellTagBody // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*lossyBody*)
lossyBody // beginDefinition;

(* The markdown of the cell without what the tag says: the code fence, the label, the bullet and the heading marker.
   Cells inside of the cell keep theirs. *)
lossyBody[ Cell[ text_String, "Print", ___ ] ] :=
    text;

lossyBody[ Cell[ code_, "ExternalLanguage", ___, $$cellEvaluationLanguage -> _String, ___ ] ] :=
    Block[ { $escapeMarkdown = False }, cellToString0 @ code ];

lossyBody[ cell_Cell ] :=
    Module[ { bare, string },
        bare = bareCell @ cell;
        string = Block[
            {
                $includeCellXML     = False,
                $preserveCellBoxes  = False,
                $graphicsLinks      = True,
                $chatInputIndicator = False,
                $delimitedCodeBlock = codeBlockQ @ bare,
                $unescapeWhitespace = unescapeWhitespaceQ @ cell (* bareCell drops Echo styles *)
            },
            Replace[ cellToString @ bare, Except[ _String ] :> "" ]
        ];
        If[ MatchQ[ bare, Cell[ __, $$headingStyle, ___ ] ],
            StringDelete[ string, StartOfString ~~ "#".. ~~ " " ],
            string
        ]
    ];

lossyBody // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*bareCell*)
bareCell // beginDefinition;

bareCell[ Cell[ a_, b___, $$itemStyle | $$subItemStyle | $$subSubItemStyle, c___ ] ] :=
    bareCell @ Cell[ a, b, "Text", c ];

bareCell[ Cell[ a_, b___, "Echo" | "EchoTiming", c___ ] ] :=
    bareCell @ Cell[ a, b, c ];

bareCell[ cell_Cell ] :=
    DeleteCases[ cell, CellLabel -> _ ];

bareCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*exactCellQ*)
exactCellQ // beginDefinition;
exactCellQ[ cell_Cell ] /; $preserveCellBoxes === Automatic := ! MatchQ[ cell, Cell[ __, $$generatedCellStyle, ___ ] ];
exactCellQ[ _Cell ] := TrueQ @ $preserveCellBoxes;
exactCellQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fasterCellToString*)
fasterCellToString[ arg_ ] :=
    Block[ { $catchingStringFail = True },
        Catch[
            With[ { string = boxToString @ arg },
                If[ StringQ @ string,
                    (* FIXME: does this actually need StringTrim here? *)
                    StringReplace[
                        StringDelete[ StringTrim @ string, "$$NO_TRIM$$" ],
                        $globalStringReplacements
                    ],
                    $Failed
                ]
            ],
            $stringFail
        ]
    ];


$globalStringReplacements = {
    (* "\[ExponentialE]"     -> "\:2147",
    "\[ImaginaryI]"       -> "\:2148", *)
    "\[Equal]"                     -> "==",
    "\[ExponentialE]"              -> "E",
    "\[ImaginaryI]"                -> "I",
    "\[InvisiblePrefixScriptBase]" -> " ",
    "\[LeftAssociation]"           -> "<|",
    "\[LeftSkeleton]"              -> "\:00AB",
    "\[LineSeparator]"             -> "\n",
    "\[Dash]"                      -> "\:2013",
    "\[LongDash]"                  -> "\:2014",
    "\[LongEqual]"                 -> "=",
    "\[NonBreakingSpace]"          -> " ",
    "\[RightAssociation]"          -> "|>",
    "\[RightSkeleton]"             -> "\:00BB",
    "\[Rule]"                      -> "->",
    "\[RuleDelayed]"               -> ":>",
    "\[LeftDoubleBracket]"         -> "[[",
    "\[RightDoubleBracket]"        -> "]]",
    "\n\n" ~~ Longest[ "\n".. ]    -> "\n\n",
    "```\n```"                     -> "```\n\n```",
    "\n\n\t\n"                     -> "\n",
    "``$$" ~~ math__ ~~ "$$``"     :> "$$"<>math<>"$$",
    Shortest[ "$$" ~~ a__ ~~ "$$$$" ~~ b__ ~~ "$$" ] :> "$$"<>a<>" "<>b<>"$$",
    link: ("``[" ~~ Except[ "]" ].. ~~ "](" ~~ Except[ ")" ].. ~~ ")``") :> StringTrim[ link, "``" ]
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Headings*)
$$titleStyle = Alternatives[
    "CFunctionName",
    "FeaturedExampleTitle",
    "GuideTitle",
    "HowToTitle",
    "ObjectName",
    "ObjectNameAlt",
    "TechNoteTitle",
    "Title",
    "TOCDocumentTitle",
    "TutorialTitle"
];

$$sectionStyle = Alternatives[
    "BatchComputationProviderSection",
    "CategorizationSection",
    "ChatBlockDivider",
    "ClassifierSection",
    "CompiledTypeSection",
    "ContextNameCell",
    "CorrespondenceTableSection",
    "DatabaseConnectionSection",
    "ElementsSection",
    "EmbeddingFormatSection",
    "EntitySection",
    "ExamplesInitializationSection",
    "ExportOptionsSection",
    "ExtendedExamplesSection",
    "FormatBackground",
    "FunctionEssaySection",
    "GuideFunctionsSection",
    "ImportExportSection",
    "ImportOptionsSection",
    "IndicatorAbbreviationSection",
    "IndicatorCategorizationSection",
    "IndicatorDescriptionSection",
    "IndicatorExampleSection",
    "IndicatorFormulaSection",
    "InterpreterSection",
    "MetadataSection",
    "MethodSection",
    "NotebookInterfaceSection",
    "NotesSection",
    "OptionsSection",
    "PredictorSection",
    "PrimaryExamplesSection",
    "ProgramSection",
    "Section",
    "Subtitle",
    "TechNoteSection",
    "TechNotesSection",
    "WorkflowHeader",
    "WorkflowNotesSection"
];

$$subsectionStyle = Alternatives[
    "CategorizationSection",
    "ExampleSection",
    "FooterHeader",
    "GuideFunctionsSubsection",
    "KeywordsSection",
    "NotesSubsection",
    "Subsection",
    "TemplatesSection",
    "WorkflowStep"
];

$$subsubsectionStyle = "Subsubsection"|"ExampleSubsection";
$$subsubsubsectionStyle = "Subsubsubsection"|"ExampleSubsubsection";
$$subsubsubsubsectionStyle = "Subsubsubsubsection"|"ExampleSubsubsubsection";

$$headingStyle = Alternatives[
    $$titleStyle,
    $$sectionStyle,
    $$subsectionStyle,
    $$subsubsectionStyle,
    $$subsubsubsectionStyle,
    $$subsubsubsubsectionStyle
];

boxToString[ (Cell|StyleBox)[ a_, $$titleStyle              , ___ ] ] := makeSection[ 1, a ];
boxToString[ (Cell|StyleBox)[ a_, $$sectionStyle            , ___ ] ] := makeSection[ 2, a ];
boxToString[ (Cell|StyleBox)[ a_, $$subsectionStyle         , ___ ] ] := makeSection[ 3, a ];
boxToString[ (Cell|StyleBox)[ a_, $$subsubsectionStyle      , ___ ] ] := makeSection[ 4, a ];
boxToString[ (Cell|StyleBox)[ a_, $$subsubsubsectionStyle   , ___ ] ] := makeSection[ 5, a ];
boxToString[ (Cell|StyleBox)[ a_, $$subsubsubsubsectionStyle, ___ ] ] := makeSection[ 6, a ];

boxToString[ Cell[ BoxData @ PaneBox[ StyleBox[ box_, style_String, ___ ], ___ ], "InlineSection", ___ ] ] :=
    Block[ { $showStringCharacters = False, $escapeMarkdown = False },
        StringJoin[
            "\n",
            boxToString @ StyleBox[ box, style ],
            "\n"
        ]
    ];

boxToString[ Cell[ __, $$delimiterStyle, ___ ] ] := $delimiterString;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*makeSection*)
makeSection // beginDefinition;

makeSection[ level_Integer, boxes0_ ] := Enclose[
    Module[ { boxes, string, prepend },
        boxes = Replace[
            boxes0,
            {
                a___,
                b_String,
                _String? (StringMatchQ[ WhitespaceCharacter... ]),
                c: Cell[ _, "ExampleCount", ___ ],
                d___
            } :> { a, StringTrim @ b <> " ", c, d },
            { 0, 1 }
        ];
        string = StringTrim @ ConfirmBy[ boxToString @ boxes, StringQ, "String" ];
        prepend = StringRepeat[ "#", level ];
        prepend <> " " <> StringDelete[ string, StartOfString ~~ "#".. ~~ " " ]
    ],
    throwInternalFailure
];

makeSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Styles*)
boxToString[ (h: Cell|StyleBox)[ a__, (FontWeight -> Bold|"Bold")|Bold, b___ ] ] /; ! TrueQ @ $bold :=
    With[ { str = Block[ { $bold = True }, boxToString @ h[ a, b ] ] },
        If[ StringMatchQ[ str, WhitespaceCharacter... ],
            str,
            "**" <> str <> "**"
        ]
    ];

boxToString[ (h: Cell|StyleBox)[ a__, (FontSlant -> Italic|"Italic")|Italic, b___ ] ] /; ! TrueQ @ $italic :=
    With[ { str = Block[ { $italic = True }, boxToString @ h[ a, b ] ] },
        If[ StringMatchQ[ str, WhitespaceCharacter... ],
            str,
            "*" <> str <> "*"
        ]
    ];

boxToString[ (h: Cell|StyleBox)[ a__, Struckthrough, b___ ] ] /; ! TrueQ @ $struckthrough :=
    With[ { str = Block[ { $struckthrough = True }, boxToString @ h[ a, b ] ] },
        "~~" <> str <> "~~"
    ];

boxToString[ (h: Cell|StyleBox)[ a__, FontVariations -> { b___, "StrikeThrough" -> True, c___ }, d___ ] ] /;
    ! TrueQ @ $struckthrough :=
        With[ { str = Block[ { $struckthrough = True }, boxToString @ h[ a, FontVariations -> { b, c }, d ] ] },
            "~~" <> str <> "~~"
        ];

boxToString[ (h: Cell|StyleBox)[ a__, ShowStringCharacters -> b: True|False, c___ ] ] :=
    Block[ { $showStringCharacters = b }, boxToString @ h[ a, c ] ];

boxToString[ (box_)[ a__, BaseStyle -> { b___, ShowStringCharacters -> c: True|False, d___ }, e___ ] ] :=
    Block[ { $showStringCharacters = c }, boxToString @ box[ a, BaseStyle -> { b, d }, e ] ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*String Normalization*)

(* Conversion Rules can specify Verbatim["..."] to prevent any further processing on strings: *)
boxToString[ Verbatim[ Verbatim ][ string_String? StringQ ] ] := string;

(* Separate definition for comments, since we don't want to add spacing around operators, etc: *)
boxToString[ boxes: RowBox @ { "(*", ___, "*)" } ] :=
    With[ { flat = Flatten[ boxes //. RowBox[ a___ ] :> a ] },
        StringReplace[ StringJoin @ flat, FromCharacterCode[ 62371 ] -> "\n" ] /; MatchQ[ flat, { ___String } ]
    ];

(* Add spacing between RowBox elements that are comma separated *)
boxToString[ "," ] := ", ";
boxToString[ RowBox[ { op: $$unspacedPrefixOperator, a_ } ] ] := op<>boxToString @ a;
boxToString[ c: $$spacedInfixOperator ] := " "<>c<>" ";
boxToString[ RowBox[ row: { ___, ","|$$spacedInfixOperator, " ", ___ } ] ] :=
    boxToString @ RowBox @ DeleteCases[ row, " " ];

(* IndentingNewline *)
boxToString[ FromCharacterCode[ 62371 ] ] := "\n\t";

boxToString[ "\[Bullet]"|"\[FilledSmallSquare]" ] := "*";

(* Invisible characters *)
boxToString[ $$invisibleCharacter ] := "";

(* Numbers *)
$$realString = With[ { d1 = DigitCharacter.., d2 = DigitCharacter... },
    (d1 ~~ ("."~~d2)) ~~ "`" ~~ ((d1 ~~ ("."~~d2)) | "") ~~ (("*^"~~d1) | "")
];

boxToString[ s_String? (StringMatchQ[ $$realString ]) ] :=
    Catch @ Module[ { held, number, res },
        held = Quiet @ ToExpression[ s, InputForm, HoldComplete ];
        If[ ! MatchQ[ held, HoldComplete[ _Real ] ], Throw @ s ];
        number = ReleaseHold @ held;
        res = ToString[ number, OutputForm ];
        If[ StringContainsQ[ res, "\n" ],
            ToString[ number, InputForm ],
            res
        ]
    ];

(* Long name characters: *)
boxToString[ char: $$longNameCharacter ] := Lookup[ $longNameCharacters, char, char ];

boxToString[ string_String ] /; StringContainsQ[ string, $$longNameCharacter|$$invisibleCharacter ] :=
    boxToString @ StringDelete[ StringReplace[ string, $longNameCharacters ], $$invisibleCharacter ];

(* StandardForm strings. A string token shown without its quotes loses them before it's split, since the rule for
   other strings below only removes quotes from both ends of one string. *)
boxToString[ s_String ] /;
    StringLength @ s < $maxStandardFormStringLength && StringContainsQ[ s, "\!\(" ~~ __ ~~ "\)" ] :=
        serializeStandardFormString @ If[ ! TrueQ @ $showStringCharacters && StringMatchQ[ s, "\"" ~~ ___ ~~ "\"" ],
            StringTake[ s, { 2, -2 } ],
            s
        ];

boxToString[ a_String ] /;
    StringLength @ a < $maxStandardFormStringLength && StringMatchQ[ a, "\""~~___~~("\\!"|"\!")~~___~~"\"" ] :=
        With[ { res = ToString @ ToExpression[ a, InputForm ] },
            (* ToExpression has already turned escapes into characters, so niceWhitespace isn't needed here *)
            If[ TrueQ @ $showStringCharacters,
                res,
                StringReplace[ StringTrim[ res, "\"" ], { "\\\"" -> "\"" } ]
            ] /; FreeQ[ res, s_String /; StringContainsQ[ s, ("\\!"|"\!") ] ]
        ];

(* A string token shown without its quotes, such as a plain-text entry of a formatted table or a heading, is written
   as the text it shows. niceWhitespace runs first, so in output cells an escaped backslash before "n" or "t" stays a
   backslash. Where markdown is escaped (text cells, link labels), the generic rule below keeps the token's "\\", which
   is also the markdown escape of a backslash. (Text that isn't a token but starts and ends with a quote is read like
   one too. This hasn't been seen in practice.) *)
boxToString[ a_String ] /;
    ! TrueQ @ $showStringCharacters && ! TrueQ @ $escapeMarkdown && StringMatchQ[ a, "\"" ~~ ___ ~~ "\"" ] :=
    ToString[
        StringReplace[ StringTake[ niceWhitespace @ a, { 2, -2 } ], { "\\\\" -> "\\", "\\\"" -> "\"" } ],
        CharacterEncoding -> $cellCharacterEncoding
    ];

(* Other strings. Where string characters are hidden, a string that starts and ends with a quote is read as a string
   token: it loses its quotes, and its escaped quotes become quotes. Other text, such as ` "y"` after bold text in a
   table entry, is kept as it is. *)
boxToString[ a_String ] :=
    niceWhitespace @ ToString[
        escapeMarkdownCharacters @
            If[ TrueQ @ $showStringCharacters || ! StringMatchQ[ a, "\"" ~~ ___ ~~ "\"" ],
                a,
                StringReplace[ StringTake[ a, { 2, -2 } ], { "\\\"" -> "\"" } ]
            ],
        CharacterEncoding -> $cellCharacterEncoding
    ];

boxToString[ a: { ___String } ] := StringJoin[ boxToString /@ a ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*niceWhitespace*)
niceWhitespace // beginDefinition;

(* In output cells, show strings such as "a\nb" on several lines. Elsewhere (text, chat input, code), "\n" and "\t"
   are kept as written. An escaped backslash is matched first, so "C:\\temp" isn't changed. *)
niceWhitespace[ s_String ] /; TrueQ @ $unescapeWhitespace :=
    StringReplace[ s, { "\\\\" -> "\\\\", "\\n" -> "\n", "\\t" -> "\t" } ];

niceWhitespace[ s_String ] := s;

niceWhitespace // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serializeStandardFormString*)
serializeStandardFormString // beginDefinition;

serializeStandardFormString[ str_String ] := Enclose[
    Catch @ Module[ { split, strings, result },
        split = StringSplit[
            str,
            {
                Shortest[ "\!\(\*" ~~ boxes__ ~~ "\)" ] :> fromBoxString @ boxes,
                Shortest[ "\!\(" ~~ raw__ ~~ "\)" ] :> StringReplace[ raw, { "\/" -> "/", "\^" -> "^" } ]
            }
        ];
        If[ MatchQ[ split, { str } ], serializeStandardFormString[ str ] = Throw @ str ];
        strings = ConfirmMatch[ boxToString /@ split, { ___String }, "Strings" ];
        result = StringJoin @ strings;
        serializeStandardFormString[ str ] = result
    ],
    throwInternalFailure
];

serializeStandardFormString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*fromBoxString*)
fromBoxString // beginDefinition;
fromBoxString[ str_String ] := fromBoxString[ str, Quiet @ ToExpression[ str, InputForm, HoldComplete ] ];
fromBoxString[ _, HoldComplete[ expr_ ] ] := expr;
fromBoxString[ str_String, _ ] := Verbatim @ ToString[ "\!\(\*" <> str <> "\)" ];
fromBoxString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Current Selection*)
boxToString[ (Cell|StyleBox|TagBox)[ boxes_, "CurrentSelection", ___ ] ] :=
    StringJoin[ $leftSelectionIndicator, boxToString @ boxes, $rightSelectionIndicator ];

(* TODO: Determine selection position from "CurrentSelection" option value *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Inline References*)
boxToString[
    Cell[ _, "InlinePersonaReference", ___, TaggingRules -> KeyValuePattern[ "PersonaName" -> name_String ], ___ ]
] := "@"<>name;

boxToString[ Cell[
    _,
    "InlineFunctionReference",
    ___,
    TaggingRules -> KeyValuePattern @ { "PromptFunctionName" -> name_String, "PromptArguments" -> args_List },
    ___
] ] := (
    needsBasePrompt[ "WolframLanguage" ];
    "LLMResourceFunction[\"" <> name <> "\"][" <> StringRiffle[ toLLMArg /@ Flatten @ { args }, ", " ] <> "]"
);

boxToString[
    Cell[
        _,
        "InlineModifierReference",
        ___,
        TaggingRules -> KeyValuePattern @ { "PromptModifierName" -> name_String, "PromptArguments" -> { } },
        ___
    ]
] := "#" <> name;

boxToString[
    Cell[
        _,
        "InlineModifierReference",
        ___,
        TaggingRules -> KeyValuePattern @ { "PromptModifierName" -> name_String, "PromptArguments" -> args_List },
        ___
    ]
] := (
    needsBasePrompt[ "WolframLanguage" ];
    StringJoin[
        "LLMSynthesize[{",
        StringRiffle[ Flatten @ { "LLMPrompt[\""<>name<>"\"]", toLLMArg /@ Flatten @ { args } }, ", " ],
        "}]"
    ]
);


toLLMArg[ ">" ] := "$RestOfCellContents";
toLLMArg[ "^" ] := "$PreviousCellContents";
toLLMArg[ "^^" ] := "$ChatHistory";
toLLMArg[ arg_ ] := ToString[ arg, InputForm ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Tools*)
(* The string has the tool's result, whose links (e.g. the images of cells that a tool read) need the rule for
   expression URIs: *)
boxToString[
    Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "ToolCall" -> s_String ], ___ ]
] := (needsExpressionURIRule @ s; s);

(* A folded run of tool calls and thoughts (see Formatting/WorkGroups.wl) gives the string of its content, which has the
   blocks and the whitespace between them as they are without the group: *)
boxToString[ Cell[ boxes_, "ChatWorkGroup", ___ ] ] :=
    boxToString @ FirstCase[ boxes, c: Cell[ _, "ChatWorkGroupContent", ___ ] :> c, "", Infinity ];

(* A group in progress in a chat notebook (left in the output if the kernel quit while the response streamed) ends with
   its inner tail, which shows text that isn't in the output: *)
boxToString[ Cell[ TextData[ { items___, Cell[ BoxData[ FormBox[ _DynamicModuleBox, TextForm ] ], ___ ] } ], "ChatWorkGroupContent", a___ ] ] :=
    boxToString @ Cell[ TextData @ { items }, "ChatWorkGroupContent", a ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Wolfram Alpha Input*)

boxToString[ NamespaceBox[
    "WolframAlphaQueryParseResults",
    DynamicModuleBox[
        { OrderlessPatternSequence[ Typeset`q$$ = query_String, Typeset`chosen$$ = code_String, ___ ] },
        ___
    ],
    ___
] ] := (
    needsBasePrompt[ "WolframAlphaInputIndicator" ];
    TemplateApply[ $wolframAlphaInputTemplate, <| "Query" -> query, "Code" -> code |> ]
);

boxToString[ NamespaceBox[
    "WolframAlphaQueryParseResults",
    DynamicModuleBox[ { ___, Typeset`chosen$$ = code_String, ___ }, ___ ],
    ___
] ] := code;

boxToString[ Cell[
    BoxData[ DynamicModuleBox[ { ___, _ = <| ___, "query" -> query_String, ___ |>, ___ }, __ ], ___ ],
    "DeployedNLInput",
    ___
] ] := (
    needsBasePrompt[ "WolframAlphaInputIndicator" ];
    "\[FreeformPrompt] " <> query
);

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* Control equals input *)
boxToString[ NamespaceBox[
    "LinguisticAssistant",
    DynamicModuleBox[ { ___, Typeset`query$$|WolframAlphaClient`Private`query$$ = query_String, ___ }, __ ],
    ___
] ] := "\[FreeformPrompt][\""<>query<>"\"]";
(* :!CodeAnalysis::EndBlock:: *)

(* FreeformEvaluate *)
boxToString[ RowBox @ { "=[", query_String, "]" } ] := "\[FreeformPrompt]["<>query<>"]";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Graphics*)

(* In a cell tag a graphic is an image link to its boxes, which are not interpreted (see $graphicsLinks): *)
boxToString[ box: $$graphicsBox ] /; TrueQ @ $graphicsLinks :=
    boxesURI[ box, True ];

boxToString[ box: GraphicsBox[ TagBox[ RasterBox[ _, r___ ], t___ ], g___ ] ] /; ! TrueQ @ $multimodalImages :=
    StringJoin[
        "\\!\\(\\*",
        StringReplace[
            inputFormString @ GraphicsBox[ TagBox[ RasterBox[ "$$DATA$$", r ], t ], g ],
            $graphicsBoxStringReplacements
        ],
        "\\)"
    ];

boxToString[ box: $$graphicsBox ] :=
    Which[
        (* If in multimodal mode, sow the rasterized box and insert the id: *)
        TrueQ @ $multimodalImages,
        toMarkdownImageBox @ box,

        (* For relatively small graphics expressions, we'll give an InputForm string *)
        TrueQ[ ByteCount @ box < $maxOutputCellStringLength ],
        (
            needsBasePrompt[ "Notebooks" ];
            truncateString @ makeGraphicsString @ box
        ),

        (* Otherwise, give the same thing you'd get in a standalone kernel*)
        True,
        (
            needsBasePrompt[ "ConversionGraphics" ];
            truncateString[
                "\\!\\(\\*" <> StringReplace[ inputFormString @ box, $graphicsBoxStringReplacements ] <> "\\)"
            ]
        )
    ];

boxToString[ System`LabeledGraphicsBox[ gfx_, label_, ___ ] ] :=
    "Labeled[" <> boxToString @ gfx <> ", " <> boxToString @ label <> "]";

$graphicsBoxStringReplacements = {
    a: DigitCharacter ~~ "." ~~ b: Repeated[ DigitCharacter, { 4, Infinity } ] :> a <> "." <> StringTake[ b, 3 ],
    "\"$$DATA$$\"" -> "...",
    "$$DATA$$" -> "..."
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*toMarkdownImageBox*)
toMarkdownImageBox // beginDefinition;

toMarkdownImageBox[ box: GraphicsBox[ TagBox[ _RasterBox, ___ ], ___ ] ] :=
    toMarkdownImageBox0 @ box;

toMarkdownImageBox[ graphics_ ] /; $multimodalImages && ByteCount @ graphics > $maxBoxSizeForImages :=
    Block[ { $multimodalImages = False },
        boxToString @ graphics
    ];

toMarkdownImageBox[ graphics_ ] :=
    toMarkdownImageBox0 @ graphics;

toMarkdownImageBox // endDefinition;


toMarkdownImageBox0 // beginDefinition;

toMarkdownImageBox0[ graphics_ ] := Enclose[
    Catch @ Module[ { uri },
        uri = ConfirmBy[ boxesToExpressionURI @ graphics, StringQ, "RasterID" ];
        uriBox[ "MarkdownImageBox", uri ]
    ],
    throwInternalFailure
];

toMarkdownImageBox0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*uriBox*)
(* The link of an image, audio or video, in a box unless it is for a chat (see $uriBoxWrappers). Either way a chat
   gets the base prompt that explains links, also for the URI of a box that was serialized before (mediaURI): *)
uriBox // beginDefinition;

uriBox[ name_String, uri_String ] := (
    needsBasePrompt[ "ExpressionURIs" ];
    If[ TrueQ @ $uriBoxWrappers, "\\!\\(\\*" <> name <> "[\"" <> uri <> "\"]\\)", uri ]
);

uriBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*boxesToExpressionURI*)
boxesToExpressionURI // beginDefinition;

boxesToExpressionURI[ RawBoxes[ boxes_ ] ] :=
    boxesToExpressionURI @ boxes;

boxesToExpressionURI[ boxes_ ] :=
    Replace[
        Quiet @ ToExpression[ boxes, StandardForm, HoldComplete ],
        {
            HoldComplete[ expr_ ] /; graphicsQ @ Unevaluated @ expr :> (
                (* Ensure that the expression is recognized as a graphics expression later: *)
                cacheBoxRaster[ boxes, expr ];
                MakeExpressionURI @ Unevaluated @ expr
            ),
            _ :> MakeExpressionURI[ "image", RawBoxes @ StyleBox[ boxes, "GraphicsRawBoxes" ] ]
        }
    ];

boxesToExpressionURI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*cacheBoxRaster*)
cacheBoxRaster // beginDefinition;
cacheBoxRaster // Attributes = { HoldRest };

cacheBoxRaster[ boxes_, expr_ ] /; $useRasterCache && $countImageTokens :=
    Catch @ Module[ { hash, img },
        hash = rasterHash @ expr;
        img = Lookup[ $rasterCache, hash, None ];
        If[ img =!= None, Throw @ img ];
        img = Block[ { $useRasterCache = False }, rasterize @ RawBoxes @ boxes ];
        $rasterCache[ hash ] = img;
        img
    ];

cacheBoxRaster[ boxes_, expr_ ] :=
    Null;

cacheBoxRaster // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Video*)
boxToString[ box: TemplateBox[ _, "VideoBox1"|"VideoBox2", ___ ] ] /;
    $multimodalImages && $generateVideoPrompt :=
        generateVideoPrompt @ box;

boxToString[ box: TemplateBox[ _, "VideoBox1"|"VideoBox2", ___ ] ] :=
    serializeVideo @ box;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*generateVideoPrompt*)
generateVideoPrompt // beginDefinition;

(* The cached string has the MarkdownImageBox of its preview or just the link, as the first call had it (see
   $uriBoxWrappers). This is not handled, since it is off ($generateVideoPrompt): *)
generateVideoPrompt[ box: TemplateBox[ _, "VideoBox1"|"VideoBox2", ___ ] ] := generateVideoPrompt[ box ] =
    With[ { video = Quiet @ ToExpression[ box, StandardForm ] },
        If[ VideoQ @ video,
            generateVideoPrompt @ video,
            "\\!\\(\\*VideoBox[...]\\)"
        ]
    ];


generateVideoPrompt[ video_? VideoQ ] := Enclose[
    Module[ { small, audio, transcript, w, h, t, d, frames, preview },

        small      = ConfirmBy[ ImageResize[ video, { UpTo[ 150 ], UpTo[ 150 ] } ], VideoQ, "Resize" ];
        audio      = ConfirmBy[ Audio @ video, AudioQ, "Audio" ];
        transcript = ConfirmBy[ SpeechRecognize[ audio, Method -> "OpenAI" ], StringQ, "Transcript" ];
        w          = 4;
        h          = 6;
        t          = ConfirmBy[ Information[ small, "Duration" ], QuantityQ, "Duration" ];
        d          = t / (w * h);
        t          = Table[ (i - 0.5) * d, { i, w * h } ];
        frames     = ConfirmMatch[ VideoExtractFrames[ small, t ], { __Image }, "Frames" ];
        preview    = ToBoxes @ ConfirmBy[ ImageAssemble[ Partition[ frames, w ], Spacings -> 3 ], ImageQ, "Assemble" ];

        StringJoin[
            "VIDEO TRANSCRIPT\n-----\n",
            transcript,
            "\n\nVIDEO PREVIEW\n-----\n",
            ConfirmBy[ toMarkdownImageBox @ preview, StringQ, "Preview" ]
        ]
    ],
    throwInternalFailure
];

generateVideoPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serializeVideo*)
serializeVideo // beginDefinition;

serializeVideo[ box: TemplateBox[ _, "VideoBox1"|"VideoBox2", ___ ] ] := mediaString[ "VideoBox", VideoQ, box ];

serializeVideo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Audio*)
boxToString[ box: TagBox[ _, _Audio`AudioBox, ___ ] ] := serializeAudio @ box;
boxToString[ box: TemplateBox[ _, "AudioBox1", ___ ] ] := serializeAudio @ box;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serializeAudio*)
serializeAudio // beginDefinition;

serializeAudio[ box_ ] := mediaString[ "AudioBox", AudioQ, box ];

serializeAudio // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*mediaString*)
(* The link of the audio or video of a box (see uriBox). Only the URI is cached (mediaURI), so that the cached value is
   the same for chats and other callers: *)
mediaString // beginDefinition;

mediaString[ name_String, test_, box_ ] := mediaString[ name, mediaURI[ test, box ] ];
mediaString[ name_String, uri_String ] := uriBox[ name, uri ];
mediaString[ name_String, None ] := "\\!\\(\\*" <> name <> "[...]\\)";

mediaString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*mediaURI*)
(* The URI of the expression of a box that passes test, or None: *)
mediaURI // beginDefinition;

mediaURI[ test_, box_ ] := mediaURI[ test, box ] =
    With[ { expr = Quiet @ ToExpression[ box, StandardForm ] },
        If[ TrueQ @ test @ expr, MakeExpressionURI @ expr, None ]
    ];

mediaURI // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Block quotes*)
boxToString[ Cell[ boxes_, "BlockQuote", ___ ] ] :=
    With[ { string = boxToString @ boxes },
        ("\n> " <> StringReplace[ string, "\n" -> "\n> " ]) /; StringQ @ string
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Inline Code*)
boxToString[ TemplateBox[ { code_ }, "ChatCodeInlineTemplate", ___ ] ] /; ! $inlineCode :=
    Block[ { $escapeMarkdown = False, $inlineCode = True },
        needsBasePrompt[ "DoubleBackticks" ];
        "``" <> boxToString @ code <> "``"
    ];

boxToString[ StyleBox[ code_, "TI", ___ ] ] /; ! $inlineCode :=
    Block[ { $escapeMarkdown = False, $inlineCode = True },
        needsBasePrompt[ "DoubleBackticks" ];
        "``" <> boxToString @ code <> "``"
    ];

boxToString[
    Cell[ BoxData[ link: TemplateBox[ _, $$refLinkTemplate, ___ ], ___ ], "InlineCode"|"InlineFormula"|"InlineWL", ___ ]
] /; ! $inlineCode := boxToString @ link;

boxToString[ Cell[ BoxData[ FormBox[ box_, TextForm, ___ ], ___ ], ___, "InlineCode"|"InlineFormula"|"InlineWL", ___ ] ] :=
    Block[ { $showStringCharacters = False, $escapeMarkdown = True }, boxToString @ box ];

boxToString[ (Cell|StyleBox)[ code_, "InlineCode"|"InlineFormula"|"InlineWL", ___ ] ] /; ! $inlineCode :=
    Block[ { $escapeMarkdown = False, $inlineCode = True },
        needsBasePrompt[ "DoubleBackticks" ];
        "``" <> boxToString @ code <> "``"
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Code Blocks*)
boxToString[ TemplateBox[ { code_, language_ }, "ChatCodeBlockTemplate" | "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", ___ ] ] :=
    Block[ { $escapeMarkdown = False },
        "\n" <> cellToString @ Replace[ code, Cell @ BoxData[ c_Cell, ___ ] :> c ] <> "\n"
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Template Boxes*)

(* Messages *)
$$messageTemplate = "MessageTemplate"|"MessageTemplate2";

boxToString[ TemplateBox[ args: { sym_String, tag_String, str0_String, ___ }, $$messageTemplate, ___ ] ] :=
    Module[ { str },
        str = If[ StringMatchQ[ str0, "\""~~__~~"\"" ],
                  Replace[ Quiet @ ToExpression[ str0, InputForm, HoldComplete ], HoldComplete[ s_String ] :> s ],
                  str0
              ];
        If[ ! StringQ @ str, str = str0 ];
        needsBasePrompt[ "WolframLanguage" ];
        sowMessageData @ args; (* Look for stack trace data *)
        sym <> "::" <> tag <> ": "<> Block[ { $escapeMarkdown = False }, boxToString @ str ]
    ];

boxToString[ TemplateBox[ args: { _, _, str0_String, ___ }, $$messageTemplate, ___ ] ] :=
    Module[ { str },
        str = If[ StringMatchQ[ str0, "\""~~__~~"\"" ],
                  Replace[ Quiet @ ToExpression[ str0, InputForm, HoldComplete ], HoldComplete[ s_String ] :> s ],
                  str0
              ];
        If[ ! StringQ @ str, str = str0 ];
        needsBasePrompt[ "WolframLanguage" ];
        sowMessageData @ args; (* Look for stack trace data *)
        Block[ { $escapeMarkdown = False }, boxToString @ str ]
    ];

(* Percent References *)
boxToString[ TemplateBox[ KeyValuePattern[ "OutNumber" -> n_Integer ], "PercentRef", ___ ] ] :=
    "%" <> ToString @ n;

(* Large Outputs *)
boxToString[ TemplateBox[ KeyValuePattern[ "shortenedBoxes" -> boxes_ ], "OutputSizeLimitTemplate", ___ ] ] :=
    boxToString @ boxes;

boxToString[ TemplateBox[ { size_ }, "OutputSizeLimit`Skeleton", ___ ] ] :=
    " <<" <> boxToString @ size <> ">> ";

(* Row *)
boxToString[ TemplateBox[ args_, "RowDefault", ___ ] ] := boxToString @ args;
boxToString[ TemplateBox[ { sep_, items__ }, "RowWithSeparator", ___ ] ] :=
    boxToString @ Riffle[ { items }, sep ];

(* Tooltips *)
boxToString[ TemplateBox[ { a_, ___ }, "PrettyTooltipTemplate", ___ ] ] := boxToString @ a;

(* Control-Equal Input *)
boxToString[ TemplateBox[ KeyValuePattern[ "query" -> query_String ], "LinguisticAssistantTemplate", ___ ] ] :=
    "\[FreeformPrompt][\""<>query<>"\"]";

boxToString[ TemplateBox[ KeyValuePattern[ "boxes" -> box_ ], "LinguisticAssistantTemplate", ___ ] ] :=
    boxToString @ box;

(* NotebookObject *)
boxToString[
    TemplateBox[ KeyValuePattern[ "label" -> label_String ], "NotebookObjectUUIDsUnsaved"|"NotebookObjectUUIDs", ___ ]
] := (
    needsBasePrompt[ "Notebooks" ];
    "NotebookObject["<>label<>"]"
);

boxToString[ TemplateBox[ { _, _, _, _, label_String, _ }, "NotebookObject", ___ ] ] :=
    "NotebookObject[(* " <> StringTrim[ label, "\"" ] <> " *)]";

(* Entity *)
$$entityBoxType = "Entity"|"EntityClass"|"EntityProperty"|"EntityType";
boxToString[ TemplateBox[ { _, box_, ___ }, $$entityBoxType, ___ ] ] := boxToString @ box;
boxToString[ TemplateBox[ _, "InertEntity", ___ ] ] := "Entity[...]";

(* Quantities *)
$$quantityBoxType = "QuantityPrefixUnit"|"QuantityPrefix"|"Quantity"|"QuantityPostfix";
boxToString[ box: TemplateBox[ _, $$quantityBoxType, ___ ] ] :=
    With[ { s = makeExpressionString @ box }, s /; StringQ @ s ];

(* DateObject *)
$$dateBoxType = "DateObject"|"TimeObject";
boxToString[ TemplateBox[ { _, boxes_, ___ }, $$dateBoxType, ___ ] ] := boxToString @ boxes;

(* Inactive *)
$$inactiveTemplate = Alternatives[
    "InactiveContinuedFractionK",
    "InactiveContinuedFractionKNoMin",
    "InactiveCurl",
    "InactiveD",
    "InactiveDifferenceDelta",
    "InactiveDifferenceDelta3",
    "InactiveDifferenceDelta4",
    "InactiveDiscreteLimit",
    "InactiveDiscreteMaxLimit",
    "InactiveDiscreteMinLimit",
    "InactiveDiscreteRatio",
    "InactiveDiscreteRatio3",
    "InactiveDiscreteRatio4",
    "InactiveDiscreteShift",
    "InactiveDiscreteShift3",
    "InactiveDiscreteShift4",
    "InactiveDiv",
    "InactiveGrad",
    "InactiveHead",
    "InactiveIntegrate",
    "InactiveLaplacian",
    "InactiveLimit",
    "InactiveLimit2Arg",
    "InactiveLimitFromAutomatic",
    "InactiveLimitFromLeft",
    "InactiveLimitFromRight",
    "InactiveLimitWithSuperscript",
    "InactiveLimitWithTooltip",
    "InactiveMaxLimit2Arg",
    "InactiveMaxLimitWithSuperscript",
    "InactiveMaxLimitWithTooltip",
    "InactiveMinLimit2Arg",
    "InactiveMinLimitWithSuperscript",
    "InactiveMinLimitWithTooltip",
    "InactivePart",
    "InactiveProduct",
    "InactiveSum"
];
boxToString[ box: TemplateBox[ { ___ }, $$inactiveTemplate, ___ ] ] :=
    With[ { str = makeExpressionString @ box }, str /; StringQ @ str ];

(* Spacers *)
boxToString[ TemplateBox[ _, "Spacer1", ___ ] ] := " ";

(* Links *)
$$refLinkTemplate = Alternatives[
    "AnyLink",
    "EntityTypeLink",
    "GrayLink",
    "GrayLinkWithIcon",
    "HyperlinkPaclet",
    "KnowLink",
    "MenuGrayLink",
    "NonWLLink",
    "OrangeLink",
    "PackageLink",
    "RefLink",
    "RefLinkPlain",
    "SearchResultLink",
    "SearchResultPageLink",
    "StringTypeLink",
    "TealLink",
    "TextRefLink",
    "WebLink",
    "WFOrangeLink"
];

boxToString[ TemplateBox[ { label_, rest__ }, "EntityTypeLink", ___ ] ] :=
    With[ { str = boxToString @ label },
        boxToString @ TemplateBox[ { "\"" <> StringTrim[ str, "\"" ] <> "\"", rest }, "StringTypeLink" ] /;
            StringQ @ str
    ];

boxToString[ TemplateBox[ { label_, uri_String, ___ }, style: $$refLinkTemplate, ___ ] ] /; $inlineCode :=
    Block[ { $showStringCharacters = stringTypeLinkQ @ style },
        boxToString @ label
    ];

boxToString[ TemplateBox[ { label_, uri_String, ___ }, style: $$refLinkTemplate, ___ ] ] :=
    Block[ { $showStringCharacters = stringTypeLinkQ @ style },
        If[ StringStartsQ[ uri, "paclet:" ],
            needsBasePrompt[ "WolframLanguage" ];
            "[" <> fixLinkLabel @ boxToString @ label <> "](" <> uri <> ")",
            "[" <> fixLinkLabel @ boxToString @ label <> "](" <> uri <> ")"
        ]
    ];

boxToString[
    ButtonBox[ label_, OrderlessPatternSequence[ BaseStyle -> "Link", ButtonData -> uri_String, ___ ] ]
] :=
    If[ StringStartsQ[ uri, "paclet:" ],
        needsBasePrompt[ "WolframLanguage" ];
        "[" <> fixLinkLabel @ boxToString @ label <> "](" <> uri <> ")",
        "[" <> fixLinkLabel @ boxToString @ label <> "](" <> uri <> ")"
    ];

boxToString[ ButtonBox[ StyleBox[ label_, "SymbolsRefLink", ___ ], ___, ButtonData -> uri_String, ___ ] ] := (
    needsBasePrompt[ "WolframLanguage" ];
    "[" <> fixLinkLabel @ boxToString @ label <> "](" <> uri <> ")"
);

boxToString[
    ButtonBox[
        label_,
        OrderlessPatternSequence[
            BaseStyle  -> "Hyperlink",
            ButtonData -> { url: _String|_URL, _ },
            ___
        ]
    ]
] := "[" <> fixLinkLabel @ boxToString @ label <> "](" <> TextString @ url <> ")";

boxToString[ TemplateBox[ { label_, url_String | URL[ url_String ] }, "HyperlinkURL", ___ ] ] :=
    Block[ { $showStringCharacters = False },
        "[" <> fixLinkLabel @ boxToString @ label <> "](" <> url <> ")"
    ];

boxToString[ TemplateBox[
    {
        label_,
        { url_String | URL[ url_String ], _ },
        __
    },
    "HyperlinkDefault"|"HyperlinkTemplate",
    ___
] ] :=
    Block[ { $showStringCharacters = False },
        "[" <> fixLinkLabel @ boxToString @ label <> "](" <> url <> ")"
    ];

boxToString[ { a___, StyleBox[ ButtonBox[ label_, opts___ ], styles___ ], b___ } ] :=
    boxToString @ { a, ButtonBox[ StyleBox[ label, styles ], opts ], b };

boxToString[ {
    a___,
    btn1: ButtonBox[ label1_, opts1___ ],
    btn2: ButtonBox[ label2_, opts2___ ],
    b___
} /; sameURLQ[ btn1, btn2 ] ] :=
    boxToString @ { a, ButtonBox[ RowBox @ { label1, label2 }, opts1 ], b };

(* TeXAssistantTemplate *)
boxToString[ TemplateBox[ KeyValuePattern[ "input" -> string_ ], "TeXAssistantTemplate", ___ ] ] := (
    needsBasePrompt[ "Math" ];
    "$$" <> string <> "$$"
);

(* Inline WL code template *)
boxToString[ TemplateBox[ KeyValuePattern[ "input" -> input_ ], "ChatbookWLTemplate", ___ ] ] :=
    Replace[
        Quiet[ ToExpression[ input, StandardForm ], ToExpression::esntx ],
        {
            string_String? StringQ :> string,
            $Failed :> "\n\n[Inline parse failure: " <> ToString[ boxToString @ input, InputForm ] <> "]",
            expr_ :> boxToString @ ToBoxes @ expr
        }
    ];

(* Keyboard keys *)
boxToString[ TemplateBox[ keys: { __String }, "Key0"|"Key1"|"Key2", ___ ] ] :=
    StringRiffle[ keys, "+" ];

(* Tabular *)
boxToString[ box: TemplateBox[ _, "Tabular", ___ ] ] :=
    With[ { str = makeExpressionString @ box },
        str /; StringQ @ str
    ];

boxToString[ TemplateBox[ KeyValuePattern[ "Main" -> main_ ], "Tabular"|"TabularRef", ___ ] ] :=
    boxToString @ main;

boxToString[ TemplateBox[
    KeyValuePattern[ "Snapshot" -> tabular_System`Tabular ],
    "TabularReferenceWrapper",
    ___
] ] := inputFormString @ Unevaluated @ tabular;

boxToString[ TemplateBox[ _, "TabularReferenceWrapper", ___ ] ] :=
    "Tabular[...]";

boxToString[ TableViewBox[ tabular_System`Tabular, ___ ] ] :=
    inputFormString @ Unevaluated @ tabular;

(* Reasoning Text *)
(* "ThinkingOpener" boxes are only in chats saved by earlier versions, which had them for unclosed think tags: *)
boxToString[ TemplateBox[ { thoughts_, _, meta_Association, ___ }, "ThinkingOpener"|"ThoughtsOpener"|"EmptyThoughts", ___ ] ] :=
    With[ { string = thoughtsToString @ thoughts },
        reasoningBoxToString[ string, meta ] /; StringQ @ string
    ];

boxToString[ TemplateBox[ { thoughts_String, _ }, "ThinkingOpener"|"ThoughtsOpener", ___ ] ] :=
    "<think>\n" <> thoughts <> "\n</think>\n";

(* Thoughts that are still streaming only have a preview, and are only shown in the streaming display: *)
boxToString[ TemplateBox[ { _ }, "StreamingThoughts", ___ ] ] :=
    "";

(* System Modeler Boxes *)
boxToString[ TemplateBox[ KeyValuePattern[ "model" -> Hold[ model_ ] ], "IOModel"|"SystemsModel", ___ ] ] :=
    inputFormString @ Unevaluated @ model;

(* Other *)
boxToString[ box: TemplateBox[ args_, name_String, ___ ] ] /;
    $templateBoxRules @ name === makeExpressionString :=
        With[ { str = makeExpressionString @ box },
            str /; StringQ @ str
        ];

boxToString[ box: TemplateBox[ args_, name_String, ___ ] ] :=
    With[ { f = $templateBoxRules @ name },
        boxToString @ f @ args /; ! MissingQ @ f && f =!= makeExpressionString
    ];

boxToString[ OverlayBox[ { a_, ___ }, ___ ] ] :=
    boxToString @ a;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*thoughtsToString*)
thoughtsToString // beginDefinition;
thoughtsToString[ thoughts_String ] := thoughts;
thoughtsToString[ thoughts_TextData ] := boxToString @ Cell[ thoughts, "Text" ];
thoughtsToString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*stringTypeLinkQ*)
stringTypeLinkQ // beginDefinition;
stringTypeLinkQ[ "StringTypeLink" ] := True;
stringTypeLinkQ[ "EntityTypeLink" ] := True;
stringTypeLinkQ[ _ ] := False;
stringTypeLinkQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*fixLinkLabel*)
fixLinkLabel // beginDefinition;

fixLinkLabel[ label_String ] /; StringTrim @ label === "\[RightGuillemet]" :=
    label;

fixLinkLabel[ label_String ] :=
    StringTrim @ StringReplace[
        label,
        {
            WhitespaceCharacter...~~"\[RightGuillemet]"~~EndOfString :> "",
            WhitespaceCharacter...~~"\[RightGuillemet]"~~ws:WhitespaceCharacter...~~EndOfString :> ws,
            "\\\\[" -> "\\\\[",
            "\\[" -> "\\\\["
        }
    ];

fixLinkLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*sameURLQ*)
sameURLQ // beginDefinition;

sameURLQ[ btn1_, btn2_ ] :=
    Catch @ Module[ { url1, url2 },
        url1 = getHyperlinkURL @ btn1;
        If[ ! StringQ @ url1, Throw @ False ];
        url2 = getHyperlinkURL @ btn2;
        If[ ! StringQ @ url2, Throw @ False ];
        url1 === url2
    ];

sameURLQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*getHyperlinkURL*)
getHyperlinkURL // beginDefinition;

getHyperlinkURL[ URL[ uri_String ] ] := uri;
getHyperlinkURL[ uri_String ] := uri;
getHyperlinkURL[ { uri_, _ } ] := getHyperlinkURL @ uri;

getHyperlinkURL[ ButtonBox[
    _,
    OrderlessPatternSequence[ BaseStyle -> "Link"|"Hyperlink", ButtonData -> uri_, ___ ]
] ] := getHyperlinkURL @ uri;

getHyperlinkURL[ _ ] :=
    Missing[ "NotAvailable" ];

getHyperlinkURL // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*TeX*)
boxToString[ FormBox[
    StyleBox[ RowBox @ { "L", StyleBox[ AdjustmentBox[ "A", ___ ], ___ ], "T", AdjustmentBox[ "E", ___ ], "X" }, ___ ],
    TraditionalForm,
    ___
] ] := "LaTeX";

boxToString[ FormBox[
    StyleBox[ RowBox @ { "T", AdjustmentBox[ "E", ___ ], "X" }, ___ ],
    TraditionalForm,
    ___
] ] := "TeX";

(* Formatted assistant math keeps the TeX it was created from, so serialize that directly instead of exporting the boxes
   with serializeTraditionalForm (which is slow, especially the first time in a session): *)
boxToString[ FormBox[
    box: TemplateBox[ KeyValuePattern[ "input" -> _String ], "TeXAssistantTemplate", ___ ],
    TraditionalForm,
    ___
] ] := boxToString @ box;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*FormBox*)
boxToString[ FormBox[ box: $$notTraditionalForm, TraditionalForm, ___ ] ] :=
    boxToString @ box;

(* A formula with a graphic is not LaTeX. serializeTraditionalForm keeps what it gives for a box, which must not be the
   image link of a cell tag (see $graphicsLinks): *)
boxToString[ FormBox[ box_, TraditionalForm, ___ ] ] /; TrueQ @ $graphicsLinks && ! FreeQ[ box, $$graphicsBox ] :=
    boxToString @ box;

boxToString[ box: FormBox[ _, TraditionalForm, ___ ] ] :=
    serializeTraditionalForm @ box;

boxToString[ FormBox[ box_, TextForm, ___ ] ] :=
    Block[ { $showStringCharacters = False, $escapeMarkdown = True }, boxToString @ box ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serializeTraditionalForm*)
serializeTraditionalForm // beginDefinition;

serializeTraditionalForm[ FormBox[ StyleBox[ a_String, "TI", ___ ], TraditionalForm, ___ ] ] :=
    With[ { b = StringTrim @ a },
        "$$" <> b <> "$$" /; StringLength @ b === 1
    ];

serializeTraditionalForm[ box0: FormBox[ inner_, ___ ] ] := serializeTraditionalForm[ box0 ] =
    Module[ { box, string },
        box = preprocessTraditionalForm @ box0;
        string = Quiet @ ExportString[ Cell @ BoxData @ box, "TeXFragment" ];
        If[ StringQ @ string && StringMatchQ[ string, "\\("~~__~~"\\)"~~WhitespaceCharacter... ],
            fixLineEndings @ StringReplace[
                StringTrim @ string,
                StartOfString~~"\\("~~math__~~"\\)"~~EndOfString :> "$$"<>math<>"$$"
            ],
            boxToString @ inner
        ]
    ];

serializeTraditionalForm // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*preprocessTraditionalForm*)
preprocessTraditionalForm // beginDefinition;

preprocessTraditionalForm[ box_ ] := box //. {
    "\[InvisiblePrefixScriptBase]" :> " "
};

preprocessTraditionalForm // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Math Boxes*)

boxToString[ SubscriptBox[ "\[InvisiblePrefixScriptBase]", x_ ] ] :=
    boxToString @ SubscriptBox[ " ", x ];

(* Derivative *)
boxToString[ SuperscriptBox[ f_, "\[Prime]", ___ ] ] :=
    "Derivative[1][" <> boxToString @ f <> "]";

boxToString[ SuperscriptBox[ f_, "\[Prime]\[Prime]", ___ ] ] :=
    "Derivative[2][" <> boxToString @ f <> "]";

boxToString[ SuperscriptBox[ f_, TagBox[ RowBox @ { "(", n_String, ")" }, Derivative ], ___ ] ] :=
    "Derivative[" <> n <> "][" <> boxToString @ f <> "]";

(* Sqrt *)
boxToString[ SqrtBox[ a_, OptionsPattern[ ] ] ] :=
    (needsBasePrompt[ "WolframLanguage" ]; "Sqrt["<>boxToString @ a<>"]");

(* Fraction *)
boxToString[ FractionBox[ a_, b_, OptionsPattern[ ] ] ] :=
    (needsBasePrompt[ "Math" ]; "(" <> operandString @ a <> "/" <> operandString @ b <> ")");

(* RadicalBox *)
boxToString[ RadicalBox[ a_, b_, ___, SurdForm -> True, ___ ] ] :=
    (needsBasePrompt[ "Math" ]; "Surd[" <> boxToString @ a <> ", " <> boxToString @ b <> "]");

boxToString[ RadicalBox[ a_, b_, OptionsPattern[ ] ] ] :=
    (needsBasePrompt[ "Math" ]; powerBaseString @ a <> "^(1/(" <> boxToString @ b <> "))");

(* Piecewise *)
boxToString[ box: TagBox[ _, "Piecewise", ___ ] ] :=
    With[ { expr = Quiet @ ToExpression[ box, StandardForm, HoldComplete ] },
        Replace[ expr, HoldComplete[ e_ ] :> inputFormString @ Unevaluated @ e ] /;
            MatchQ[ expr, HoldComplete[ _Piecewise ] ]
    ];

(* Placeholder *)
boxToString[ TagBox[ FrameBox[ label_, ___ ], "Placeholder", ___ ] ] := (
    needsBasePrompt[ "Placeholders" ];
    "Placeholder[" <> Block[ { $showStringCharacters = True }, boxToString @ label ] <> "]"
);

(* CenteredInterval *)
boxToString[
    TemplateBox[ KeyValuePattern[ "Interpretation" -> int_InterpretationBox ], "CenteredInterval", ___ ]
] := boxToString @ int;

(* DoubleStruck Capitals *)
boxToString[ TemplateBox[ { }, "Integers" , ___ ] ] := "\:2124";
boxToString[ TemplateBox[ { }, "Reals"    , ___ ] ] := "\:211d";
boxToString[ TemplateBox[ { }, "Complexes", ___ ] ] := "\:2102";

(* C *)
boxToString[ TemplateBox[ { n_ }, "C", ___ ] ] := "C[" <> boxToString @ n <> "]";

(* Typesetting *)
boxToString[ SubscriptBox[ a_, b_, OptionsPattern[ ] ] ] :=
    If[ concatenateScriptsQ[ a, b ],
        StringJoin[ boxToString @ a, boxToString @ b ],
        "Subscript[" <> boxToString @ a <> ", " <> boxToString @ b <> "]"
    ];

boxToString[ SubsuperscriptBox[ a_, b_, c_, OptionsPattern[ ] ] ] :=
    If[ concatenateScriptsQ[ a, b, c ],
        boxToString @ a <> boxToString @ b <> boxToString @ c,
        StringJoin[
            "Subsuperscript[",
            boxToString @ a,
            ", ",
            boxToString @ b,
            ", ",
            boxToString @ c,
            "]"
        ]
    ];

boxToString[ OverscriptBox[ a_, b_, OptionsPattern[ ] ] ] :=
    "Overscript[" <> boxToString @ a <> ", " <> boxToString @ b <> "]";

boxToString[ UnderscriptBox[ a_, b_, OptionsPattern[ ] ] ] :=
    "Underscript[" <> boxToString @ a <> ", " <> boxToString @ b <> "]";

boxToString[ UnderoverscriptBox[ a_, b_, c_, OptionsPattern[ ] ] ] := StringJoin[
    "Underoverscript[",
    boxToString @ a,
    ", ",
    boxToString @ b,
    ", ",
    boxToString @ c,
    "]"
];

boxToString[ box_RadicalBox ] :=
    With[ { s = makeExpressionString @ box }, s /; StringQ @ s ];

(* Other *)
boxToString[ (box: $boxOperators)[ a_, b_, OptionsPattern[ ] ] ] :=
    Module[ { a$, b$ },
        a$ = powerBaseString @ a;
        b$ = operandString @ b;
        If[ StringQ @ a$ && StringQ @ b$,
            a$ <> $boxOp @ box <> b$,
            { a$, b$ }
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*operandString*)

(* Strings are assumed to be a single token, since typesetting splits anything else into a RowBox: *)
$$singleTermBox = Alternatives[
    _String,
    _FractionBox,
    _SqrtBox,
    _SubscriptBox,
    _SuperscriptBox,
    RowBox @ { "(", _, ")" },
    RowBox @ { _, "[", _, "]" }
];

operandString // beginDefinition;

(* Anything other than a single term might serialize with a lower precedence operator than the one it's used with: *)
operandString[ box_ ] := operandString[ box, $$singleTermBox ];

operandString[ box_, singleTerm_ ] :=
    If[ MatchQ[ stripBoxWrappers @ box, singleTerm ],
        boxToString @ box,
        "(" <> boxToString @ box <> ")"
    ];

operandString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*powerBaseString*)
powerBaseString // beginDefinition;

(* Powers are right associative, so a power is the one single term that can't be the base of another power as-is: *)
powerBaseString[ box_ ] := operandString[ box, Except[ _SuperscriptBox, $$singleTermBox ] ];

powerBaseString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*concatenateScriptsQ*)
concatenateScriptsQ // beginDefinition;

(* Inline code writes scripts as plain text (e.g. x1 or f1n), which is only unambiguous if no part has an operator: *)
concatenateScriptsQ[ boxes__ ] := TrueQ @ $inlineCode && AllTrue[ { boxes }, plainScriptPartQ ];

concatenateScriptsQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*plainScriptPartQ*)
plainScriptPartQ // beginDefinition;

plainScriptPartQ[ box_ ] := MatchQ[
    Replace[ stripBoxWrappers @ box, RowBox[ parts_List ] :> RowBox[ stripBoxWrappers /@ parts ] ],
    _String | RowBox @ { _String? (StringMatchQ[ WordCharacter.. ]).. }
];

plainScriptPartQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*stripBoxWrappers*)
stripBoxWrappers // beginDefinition;

(* These only change how their contents are displayed, and are common in documentation: *)
stripBoxWrappers[ (StyleBox|TagBox)[ box_, ___ ] ] := stripBoxWrappers @ box;
stripBoxWrappers[ box_ ] := box;

stripBoxWrappers // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Large Outputs*)

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
boxToString[
    InterpretationBox[
        boxes_,
        If[ _Integer === $SessionID, Out[ _ ], ___ ],
        ___
    ]
] := (
    needsBasePrompt[ "WolframLanguage" ];
    outputSizeLimitString @ boxes
);
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*outputSizeLimitString*)
outputSizeLimitString // beginDefinition;

outputSizeLimitString[ boxes_ ] :=
    FirstCase[
        boxes,
        HoldPattern @ TagBox[ b_, Short[ #, ___ ] &, ___ ] :> boxToString @ b,
        boxToString @ boxes,
        Infinity
    ];

outputSizeLimitString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Iconized Expressions*)

(* Code that the AI folded (see formatIconizedObjectBoxes) is given in full, unlike other iconized expressions: *)
boxToString[ InterpretationBox[
    DynamicModuleBox[ _, TemplateBox[ { _, label_, ___ }, "IconizedObject", ___ ], ___ ],
    code_,
    ___,
    BaseStyle -> "FoldedCode",
    ___
] ] := StringJoin[
    "IconizedObject[",
    inputFormString @ Unevaluated @ code,
    Replace[
        label,
        {
            StyleBox[ name_, "IconizedCustomName", ___ ] :>
                ", " <> Block[ { $showStringCharacters = True }, boxToString @ name ],
            _ :> ""
        }
    ],
    "]"
];

boxToString[
    InterpretationBox[ DynamicModuleBox[ { ___ }, iconized: TemplateBox[ _, "IconizedObject", ___ ] ], expr_, ___ ]
] := serializeIconizedObject[ iconized, HoldComplete @ expr ];

boxToString[ box: TemplateBox[ _, "IconizedObject", ___ ] ] :=
    serializeIconizedObject[ box, None ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serializeIconizedObject*)
serializeIconizedObject // beginDefinition;

serializeIconizedObject[
    TemplateBox[ { _, (StyleBox|TagBox)[ n_, "IconizedCustomName"|"IconizedName", ___ ], ___ }, "IconizedObject" ],
    _
] :=
    Block[ { $showStringCharacters = False },
        "IconizedObject[\[LeftSkeleton]" <> boxToString @ n <> "\[RightSkeleton]]"
    ];

serializeIconizedObject[ TemplateBox[ { _, "ListIcon", ___ }, "IconizedObject", ___ ], _ ] := "{...}";
serializeIconizedObject[ TemplateBox[ { _, "AssociationIcon", ___ }, "IconizedObject", ___ ], _ ] := "<|...|>";
serializeIconizedObject[ TemplateBox[ { _, "StringIcon", ___ }, "IconizedObject", ___ ], _ ] := "\"...\"";
serializeIconizedObject[ TemplateBox[ { _, "SequenceIcon", ___ }, "IconizedObject", ___ ], _ ] := "...";

serializeIconizedObject[ TemplateBox[ _, "IconizedObject", ___ ], HoldComplete[ (s_Symbol)[ ___ ] ] ] :=
    ToString @ Unevaluated @ s <> "[...]";

serializeIconizedObject[ TemplateBox[ _, "IconizedObject", ___ ], _ ] := "...";

serializeIconizedObject // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Definitions*)
boxToString[ InterpretationBox[ GridBox[ boxes_List, ___ ], (Definition|FullDefinition)[ ___ ], ___ ] ] := (
    needsBasePrompt[ "WolframLanguage" ];
    StringRiffle[ DeleteCases[ StringTrim[ boxToString /@ gridFlatten @ boxes ], "" ], "\n\n" ]
);

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*gridFlatten*)
gridFlatten // beginDefinition;
gridFlatten[ GridBox[ grid_List, ___ ] ] := gridFlatten @ Flatten @ grid;
gridFlatten[ boxes_List ] := Flatten[ gridFlatten /@ boxes ];
gridFlatten[ other_ ] := other;
gridFlatten // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Tables*)
$simplifyTables = True;

boxToString[ GridBox[ { { box_ } }, ___ ] ] /; $simplifyTables :=
    boxToString @ box;

boxToString[ GridBox[ { row: { ___ } }, ___ ] ] /; $simplifyTables :=
    boxToString @ RowBox @ Riffle[ row, "\t" ];

boxToString[ TagBox[ GridBox[ items_List, ___ ], "Column" ] ] /; $simplifyTables :=
    StringRiffle[ boxToString /@ items, "\n" ];

(* Columns with headings: *)
boxToString[ TagBox[ grid_GridBox, { _, OutputFormsDump`HeadedColumns }, ___ ] ] :=
    Block[ { $columnHeadings = True }, boxToString @ grid ];

boxToString[ GridBox[ grid_, a___, GridBoxDividers -> { ___, "Rows" -> { False, True, False... }, ___ }, b___ ] ] :=
    Block[ { $columnHeadings = True }, boxToString @ GridBox[ grid, a, b ] ];

boxToString[ GridBox[ grid_, a___, GridBoxDividers -> { ___, "RowsIndexed" -> { 2 -> _ }, ___ }, b___ ] ] :=
    Block[ { $columnHeadings = True }, boxToString @ GridBox[ grid, a, b ] ];

(* Columns combined via row: *)
boxToString[ box: GridBox[ grids: { { GridBox[ _? MatrixQ, ___ ].. } }, ___ ] ] :=
    Module[ { subGrids, dim, reshaped, spliced },
        subGrids = Cases[ grids, GridBox[ m_, ___ ] :> m, { 2 } ];
        dim = Max /@ Transpose[ Dimensions /@ subGrids ];
        reshaped = (ArrayReshape[ #1, dim, "" ] &) /@ subGrids;
        spliced = Flatten /@ Transpose @ reshaped;
        boxToString @ GridBox @ spliced
    ];

boxToString[ box: GridBox[ grid_? MatrixQ, ___ ] ] :=
    Module[ { strings, tr, colSizes, padded, columns },
        strings = Block[ { $maxOutputCellStringLength = 2*$cellPageWidth, $inlineCode = True },
            Map[ truncateString@*escapeTableCharacters@*boxToString, grid, { 2 } ]
        ];
        (
            tr       = Transpose @ strings /. "\[Null]"|"\[InvisibleSpace]" -> "";
            tr       = Select[ tr, AnyTrue[ #, Not @* StringMatchQ[ WhitespaceCharacter... ] ] & ];
            colSizes = Max[ #, 1 ] & /@ Map[ StringLength, tr, { 2 } ];
            padded   = padColumns[ colSizes, tr ];
            columns  = StringRiffle[ #, " | " ] & /@ padded;
            If[ TrueQ @ $columnHeadings,
                riffleTableString[ "| "<>#<> " |" & /@ insertColumnDelimiter[ columns, colSizes, box ] ],
                riffleTableString[
                    "| "<>#<> " |" & /@ Join[
                        {
                            If[ AnyTrue[ colSizes, GreaterThan[ $cellPageWidth ] ],
                                StringRiffle[ StringRepeat[ " ", Min[ 3, # ] ] & /@ colSizes, " | " ],
                                StringRiffle[ StringRepeat[ " ", # ] & /@ colSizes, " | " ]
                            ],
                            StringRiffle[ createAlignedDelimiters[ colSizes, box ], " | " ]
                        },
                        columns
                    ]
                ]
            ]
        ) /; AllTrue[ strings, StringQ, 2 ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*riffleTableString*)
riffleTableString // beginDefinition;

riffleTableString[ rows: { ___String } ] := Enclose[
    Catch @ Module[ { count, lengths, max, a, b, remaining, removed, message },
        count = Length @ rows;
        If[ count <= 3, Throw @ StringRiffle[ rows, "\n" ] ];
        lengths = StringLength @ rows;

        max = ConfirmMatch[
            Replace[ $maxCellStringLength, Except[ $$size ] :> $defaultMaxCellStringLength ],
            $$size,
            "Max"
        ];

        If[ Total @ lengths <= max, Throw @ StringRiffle[ rows, "\n" ] ];
        a = Max[ LengthWhile[ Accumulate @ lengths, # <= Floor[ 2 * (max / 3) ] & ], 3 ];
        (* The first three rows are always kept, so they can use up the whole budget on their own: *)
        remaining = ConfirmMatch[ Max[ 0, max - Total @ lengths[[ 1;;a ]] ], $$size, "Remaining" ];
        b = LengthWhile[ Accumulate @ Reverse @ lengths, # <= remaining & ];
        removed = ConfirmMatch[ count - (a + b), $$size, "Removed" ];
        If[ removed === 0, Throw @ StringRiffle[ rows, "\n" ] ];
        $cellTruncated = True;

        message = ConfirmBy[
            Replace[
                removed,
                {
                    1 :> "one row removed",
                    _? Positive :> ToString @ removed <> " rows removed"
                }
            ],
            StringQ,
            "Message"
        ];

        StringRiffle[
            Join[
                rows[[ 1;;a ]],
                { "\[LeftSkeleton]" <> message <> "\[RightSkeleton]" },
                rows[[ -b ;; All ]]
            ],
            "\n"
        ]
    ],
    throwInternalFailure
];

riffleTableString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*padColumns*)
padColumns // beginDefinition;

padColumns[ colSizes0_, tr_ ] :=
    Module[ { colSizes },
        colSizes = If[ AnyTrue[ colSizes0, GreaterThan[ $cellPageWidth ] ], Clip[ colSizes0, { 1, 3 } ], colSizes0 ];
        Transpose @ Apply[ padColumn, Transpose @ { tr, colSizes }, { 1 } ]
    ];

padColumns // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*padColumn*)
padColumn // beginDefinition;
padColumn[ string_String, size_Integer ] := If[ StringLength @ string >= size, string, StringPadRight[ string, size ] ];
padColumn[ strings_List, size_Integer ] := padColumn[ #, size ] & /@ strings;
padColumn // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*escapeTableCharacters*)
escapeTableCharacters // beginDefinition;
escapeTableCharacters[ str_String ] := StringReplace[ str, { "|" -> "\\|", "\n" -> " " } ];
escapeTableCharacters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*insertColumnDelimiter*)
insertColumnDelimiter // beginDefinition;

insertColumnDelimiter[ { headings_String, rows__String }, colSizes: { __Integer }, box_ ] := {
    headings,
    StringRiffle[ createAlignedDelimiters[ colSizes, box ], " | " ],
    rows
};

insertColumnDelimiter[ rows_List, _List, box_ ] := rows;

insertColumnDelimiter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*createAlignedDelimiters*)
createAlignedDelimiters // beginDefinition;

createAlignedDelimiters[ colSizes_, GridBox[ ___, GridBoxAlignment -> { ___, "Columns" -> alignments_, ___ }, ___ ] ] :=
    createAlignedDelimiters[ colSizes, alignments ];

createAlignedDelimiters[ colSizes_, _GridBox ] :=
    If[ AnyTrue[ colSizes, GreaterThan[ $cellPageWidth ] ],
        StringRepeat[ "-", Min[ 3, Max[ #, 1 ] ] ] & /@ colSizes,
        StringRepeat[ "-", Min[ $cellPageWidth, Max[ #, 1 ] ] ] & /@ colSizes
    ];

createAlignedDelimiters[ colSizes_List, alignments_List ] /; Length @ colSizes === Length @ alignments :=
    createAlignedDelimiter @@@ Transpose @ {
        colSizes,
        Replace[
            alignments,
            { (Center|"Center"|{Center|"Center"}).. } :> ConstantArray[ Automatic, Length @ colSizes ]
        ]
    };

createAlignedDelimiters[ colSizes_List, { a: Except[ { _ } ]..., { repeat_ }, b: Except[ { _ } ]... } ] :=
    Module[ { total, current, need, expanded, full, alignments },
        total      = Length @ colSizes;
        current    = Length @ { a, b };
        need       = Max[ total - current, 0 ];
        expanded   = ConstantArray[ repeat, need ];
        full       = Join[ { a }, expanded, { b } ];
        alignments = Take[ full, UpTo @ total ];
        createAlignedDelimiter @@@ Transpose @ {
            If[ AnyTrue[ colSizes, GreaterThan[ $cellPageWidth ] ], Clip[ colSizes, { 1, 3 } ], colSizes ],
            Replace[ alignments, { (Center|"Center").. } :> ConstantArray[ Automatic, total ] ]
        }
    ];

createAlignedDelimiters[ colSizes_List, { alignment: Except[ _List ] } ] :=
    createAlignedDelimiters[ colSizes, ConstantArray[ alignment, Length @ colSizes ] ];

createAlignedDelimiters[ colSizes_List, alignments_List ] /; Length @ alignments =!= Length @ colSizes :=
    createAlignedDelimiters[ colSizes, PadRight[ alignments, Length @ colSizes, Automatic ] ];

createAlignedDelimiters // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*createAlignedDelimiter*)
createAlignedDelimiter // beginDefinition;
createAlignedDelimiter[ size_Integer, "Left"  | Left   ] := ":" <> StringRepeat[ "-", Max[ size-1, 1 ] ];
createAlignedDelimiter[ size_Integer, "Right" | Right  ] := StringRepeat[ "-", Max[ size-1, 1 ] ] <> ":";
createAlignedDelimiter[ size_Integer, "Center"| Center ] := ":" <> StringRepeat[ "-", Max[ size-2, 1 ] ] <> ":";
createAlignedDelimiter[ size_Integer, { alignment_ } ] := createAlignedDelimiter[ size, alignment ];
createAlignedDelimiter[ size_Integer, _ ] := StringRepeat[ "-", Max[ size, 1 ] ];
createAlignedDelimiter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Documentation Notebooks*)
boxToString[ Cell[ boxes_, ___, "ObjectNameGrid", ___ ] ] :=
    Module[ { header, note, version },
        header = "# " <> StringDelete[
            FirstCase[
                boxes,
                Cell[ name_, ___, "ObjectName", ___ ] :> boxToString @ name,
                boxToString @ boxes,
                Infinity
            ],
            StartOfString~~("#"..)~~WhitespaceCharacter..
        ];

        note = FirstCase[
            boxes,
            StyleBox[ box_, "PrerequisiteTag" ] :> boxToString @ box,
            "",
            Infinity
        ];

        If[ StringQ @ note && note =!= "",
            note = "\:26A0 *" <> StringTrim[ note, "\"" ] <> "*"
        ];

        version = FirstCase[
            boxes,
            TooltipBox[ StyleBox[ _, "NewInGraphic", ___ ], box_, ___ ] :> boxToString @ box,
            "",
            Infinity
        ];

        If[ StringQ @ version && version =!= "",
            version = "*" <> StringTrim[ version, "\"" ] <> "*"
        ];

        StringRiffle[
            Select[ { header, note, version }, StringQ @ # && # =!= "" & ],
            "\n"
        ]
    ];

boxToString[ Cell[
    BoxData @ GridBox @ { { Cell[ _BoxData, ___ ], Cell[ note_, "ObsolescenceNote"|"AwaitingReviewNote", ___ ] } },
    "ObsolescenceNote"|"AwaitingReviewNote",
    ___
] ] := "\:26A0 " <> boxToString @ note;

boxToString[ DynamicBox[ If[ True, cell_Cell, __ ], ___ ] ] :=
    boxToString @ cell;

boxToString[ Cell[ boxes_, "FunctionEssay", ___ ] ] :=
    boxToString @ boxes <> "\n\n";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Guide Pages*)
boxToString[ GridBox[ { { cell: Cell[ _, "GuideTitle", ___ ], TagBox[ _ButtonBox, __ ] } }, ___ ] ] :=
    boxToString @ cell;

boxToString[ Cell[
    BoxData[ GridBox[ { { cell: Cell[ _, "GuideTitle", ___ ], TagBox[ _ButtonBox, ___ ] } }, ___ ], ___ ],
    "GuideTitle",
    ___
] ] := boxToString @ cell;

(* ctrl+= hints on entity-related guide pages: *)
boxToString[ Cell[
    TextData @ {
        Cell[ BoxData[ _GraphicsBox, ___ ], "InlineOutput", ___ ],
        a__,
        b: Cell[ BoxData[ TemplateBox[ { "ctrl", "\[LongEqual]"|"=" }, "Key1", ___ ], ___ ], ___ ],
        c__
    },
    "GuideText",
    d___
] ] :=
    With[ { str = boxToString @ Cell[ TextData @ { a, b, c }, "GuideText", d ] },
        "\[FreeformPrompt][\"...\"]"<>str /; StringQ @ str
    ];

(*Inline function listings:*)
boxToString[ Cell[ a_, "InlineGuideFunctionListing", ___ ] ] :=
    With[
        {
            str = boxToString[
                a /. b: TemplateBox[ _, "EntityTypeLink", ___ ] :>
                    RowBox @ { " \[FilledVerySmallSquare] ", b, " \[FilledVerySmallSquare] " }
            ]
        },
        StringReplace[
            str,
            inline: StringExpression[
                StartOfLine,
                Except[ "\n" ]..,
                Whitespace,
                "\[FilledVerySmallSquare]",
                Whitespace,
                Except[ "\n" ]..,
                EndOfLine
            ] :> StringRiffle[
                "* " <> # & /@ StringSplit[ inline, Whitespace~~"\[FilledVerySmallSquare]"~~Whitespace ],
                "\n"
            ]
        ] /; StringQ @ str
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Workflow Pages*)
boxToString[ Cell[ a_, "WorkflowRelatedFunctions", ___ ] ] :=
    Module[ { items },
        items = Cases[ a, b: TemplateBox[ { __ }, $$refLinkTemplate, ___ ] :> boxToString @ b, Infinity ];
        If[ items === { },
            "",
            StringRiffle[ items, "\n\n" ]
        ]
    ];

(* Annotated input and outputs: *)
regroupAnnotationItems // beginDefinition;

regroupAnnotationItems[ { OrderlessPatternSequence[
    StyleBox[ inLabel_String, "CellLabel", ___ ] /; StringContainsQ[ inLabel, "In[" ~~ DigitCharacter.. ~~ "]" ],
    StyleBox[ outLabel_String, "CellLabel", ___ ] /; StringContainsQ[ outLabel, "Out[" ~~ DigitCharacter.. ~~ "]" ],
    StyleBox[ input_, "Input", ___ ],
    StyleBox[ output_, "Output", ___ ]
] } ] := {
    Cell[ BoxData @ input, "Input", CellLabel -> StringTrim[ inLabel, "\"" ] ],
    Cell[ BoxData @ output, "Output", CellLabel -> StringTrim[ outLabel, "\"" ] ]
};

regroupAnnotationItems[ items_List ] := SequenceReplace[
    items,
    { StyleBox[ label_String, "CellLabel", ___ ], StyleBox[ content_, style: "Input"|"Output", ___ ] } :>
        Cell[ BoxData @ content, style, CellLabel -> StringTrim[ label, "\"" ] ]
];

regroupAnnotationItems // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Format Pages*)
boxToString[ Cell[ boxes_, "FormatUsage", ___ ] ] :=
    Catch @ Module[ { items },
        items = DeleteCases[
            StringTrim @ Cases[
                boxes,
                Cell[ b_, ___, "FormatUsage", ___ ] :> boxToString @ b,
                Infinity
            ],
            ""
        ];
        If[ items === { }, Throw @ boxToString @ boxes ];
        StringRiffle[ "* " <> # & /@ items, "\n" ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Usage*)
$$usageStyle = "Usage"|"CFunctionUsage"|"EntityUsage";
boxToString[ Cell[ BoxData[ GridBox[ grid_? MatrixQ, ___ ] ], $$usageStyle, ___ ] ] :=
    Block[ { $escapeMarkdown = True }, StringRiffle[ docUsageString /@ grid, "\n\n" ] ];

boxToString[ Cell[ boxes_, $$usageStyle, ___ ] ] :=
    Block[ { $escapeMarkdown = True }, docUsageString @ boxes ];

(**********************************************************************************************************************)
docUsageString // beginDefinition;

docUsageString[ row_List ] :=
    Block[ { $inlineCode = True },
        StringReplace[
            StringJoin[ boxToString /@ row ],
            WhitespaceCharacter...~~"\[LineSeparator]"~~WhitespaceCharacter... -> " "
        ]
    ];

docUsageString[ (TextData|BoxData)[ boxes_, ___ ] ] :=
    docUsageString @ Flatten @ { boxes };

docUsageString[ str_String ] :=
    str;

docUsageString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Tutorial Pages*)
boxToString[ Cell[ boxes_, "TechNoteCaption", ___ ] ] :=
    "*" <> StringTrim @ boxToString @ boxes <> "*";

boxToString[ Cell[ boxes_, "TechNoteTableText", ___ ] ] :=
    StringDelete[ boxToString @ boxes, StartOfString~~("\[FilledSmallSquare]"|WhitespaceCharacter).. ];

boxToString[ Cell[ boxes_, "DefinitionBox", ___ ] ] :=
    Block[ { $simplifyTables = False }, boxToString @ boxes ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*SeeAlso*)
boxToString[
    Cell[ __, "SeeAlsoSection", ___, TaggingRules -> KeyValuePattern[ "SeeAlsoGrid" -> grid_ ], ___ ]
] := seeAlsoSection @ grid;

boxToString[ Cell[ BoxData[ grid_GridBox, ___ ], ___, "SeeAlsoSection", ___ ] ] :=
    seeAlsoSection @ grid;

boxToString[ Cell[ boxes_, "SeeAlsoSection", ___ ] ] :=
    makeSection[ 2, boxes ];

(**********************************************************************************************************************)
seeAlsoSection // beginDefinition;

seeAlsoSection[ grid_ ] :=
    Module[ { header, items },
        header = "## See Also\n";
        items = Cases[
            grid,
            b: TemplateBox[ { __ }, $$refLinkTemplate, ___ ] :>
                "* " <> boxToString @ b,
            Infinity
        ];
        If[ items === { }, "", StringRiffle[ Flatten @ { header, items }, "\n" ] ]
    ];

seeAlsoSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Related Links / More About*)
$$relatedGuideSection     = "MoreAboutSection"|"GuideMoreAboutSection"|"FeaturedExampleMoreAboutSection"|"TutorialMoreAboutSection";
$$relatedWorkflowsSection = "RelatedWorkflowsSection"|"GuideRelatedWorkflowsSection"|"GuideWorkflowGuidesSection";
$$relatedTutorialSection  = "TutorialsSection"|"GuideTutorialsSection"|"RelatedTutorialsSection";
$$relatedLinksSection     = "RelatedLinksSection"|"GuideRelatedLinksSection"|"TutorialRelatedLinksSection";

boxToString[ Cell[ grid_, $$relatedGuideSection, ___ ] ] :=
    relatedLinksSection[ grid, $$relatedGuideSection, "Related Guides" ];

boxToString[ Cell[ grid_, $$relatedWorkflowsSection, ___ ] ] :=
    relatedLinksSection[ grid, $$relatedWorkflowsSection, "Related Workflows" ];

boxToString[ Cell[ grid_, $$relatedTutorialSection, ___ ] ] :=
    relatedLinksSection[ grid, $$relatedTutorialSection, "Related Tutorials" ];

boxToString[ Cell[ grid_, $$relatedLinksSection, ___ ] ] :=
    relatedLinksSection[ grid, $$relatedLinksSection, "Related Links" ];

(**********************************************************************************************************************)
relatedLinksSection // beginDefinition;

relatedLinksSection[ grid_, style_, header0_String ] := Enclose[
    Catch @ Module[ { header, items, string },

        header = ConfirmBy[
            FirstCase[
                grid,
                StyleBox[ box_, style, ___ ] :> "## " <> boxToString @ box,
                "## "<>header0,
                Infinity
            ],
            StringQ,
            "Header"
        ];

        items = Cases[
            grid,
            b: (TemplateBox[ { __ }, $$refLinkTemplate, ___ ]|ButtonBox[ __, BaseStyle -> "Link", ___ ]) :>
                "* " <> ConfirmBy[ boxToString @ DeleteCases[ b, _GraphicsBox, Infinity ], StringQ, "Item" ],
            Infinity
        ];

        If[ items === { }, Throw @ makeSection[ 2, grid ] ];

        string = StringRiffle[ Flatten @ { header<>"\n", items }, "\n" ];

        StringReplace[
            string,
            {
                Shortest[
                    StringExpression[
                        "[",
                        label1: Except[ "\n" ]...,
                        "](",
                        url1: Except[ ")" ]..,
                        ")\n* [",
                        label2: Except[ "\n" ]...,
                        "](",
                        url2: Except[ ")" ]..,
                        ")"
                    ] /; url1 === url2
                ] :> "["<>label1<>label2<>"]("<>url1<>")",

                "[``" ~~ name: Repeated[ "$"|LetterCharacter|DigitCharacter, { 1, 80 } ] ~~ "``](paclet:" :>
                    "["<>name<>"](paclet:"
            }
        ]
    ],
    throwInternalFailure
];

relatedLinksSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*History Section*)
boxToString[ Cell[ BoxData[ grid_, ___ ], "HistorySection", ___ ] ] := Enclose[
    Module[ { header, items },

        header = ConfirmBy[
            FirstCase[
                grid,
                StyleBox[ box_, "HistorySection", ___ ] :> "## " <> boxToString @ box,
                "## History",
                Infinity
            ],
            StringQ,
            "Header"
        ];

        items = DeleteDuplicates @ Cases[
            grid,
            c: Cell[ __, "History", ___ ] :> "* " <> boxToString @ c,
            Infinity
        ];

        If[ items === { }, "", StringRiffle[ Flatten @ { header<>"\n", items }, "\n" ] ]
    ],
    throwInternalFailure
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*Other Documentation*)

(* Example delimiters and other cells that reset the line counter: *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
boxToString[ InterpretationBox[ box_, $Line = 0;, ___ ] ] :=
    boxToString @ box;
(* :!CodeAnalysis::EndBlock:: *)

boxToString[ ButtonBox[
    _,
    OrderlessPatternSequence[ BaseStyle -> "ExtendedExamplesLink", ButtonData :> "ExtendedExamples", ___ ]
] ] := "";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Resource Definition Notebooks*)

(* Function Usage *)
boxToString[ Cell[ code_, "UsageInputs", ___ ] ] /; ! $inlineCode :=
    Block[ { $escapeMarkdown = False, $inlineCode = True },
        needsBasePrompt[ "DoubleBackticks" ];
        "``" <> boxToString @ code <> "``"
    ];

boxToString[ Cell[ description_, "UsageDescription", ___  ] ] :=
    "$$NO_TRIM$$\t" <> boxToString @ description;

(* Text from info buttons: *)
boxToString[
    PaneSelectorBox[ { ___, True -> button: TemplateBox[ _, "MoreInfoOpenerButtonTemplate", ___ ], ___ }, ___ ]
] := boxToString @ button;

boxToString[ TemplateBox[ { _, info_ }, "MoreInfoOpenerButtonTemplate", ___ ] ] :=
    With[ { inner = boxToString @ info },
        StringJoin[
            "\n\n<instructions>",
            If[ StringContainsQ[ inner, "\n" ],
                "\n" <> inner <> "\n",
                inner
            ],
            "</instructions>\n\n"
        ]
    ];

(* OS-specific displays: *)
boxToString[ DynamicBox[ ToBoxes[ If[ $OperatingSystem === os_String, a_, b_ ], StandardForm ], ___ ] ]:=
    With[ { stringify = If[ TrueQ @ $showStringCharacters, inputFormString, ToString ] },
        If[ $OperatingSystem === os, stringify @ a, stringify @ b ]
    ];

boxToString[ DynamicBox[ If[ $OperatingSystem === os_String, a_, b_ ], ___ ] ] :=
    If[ $OperatingSystem === os, boxToString @ a, boxToString @ b ];

(* Checkboxes: *)
boxToString[ Cell[
    BoxData[ TagBox[ grid_GridBox, "Grid", ___ ], ___ ],
    ___,
    CellTags -> { ___, "CheckboxCell", ___ },
    ___
] ] :=
    Block[ { $showStringCharacters = False },
        StringRiffle[
            Cases[
                grid,
                { checkbox_CheckboxBox, ___, label: _StyleBox | _String } :>
                    StringRiffle @ { boxToString @ checkbox, boxToString @ label },
                Infinity
            ],
            "\n"
        ]
    ];

boxToString[ CheckboxBox[ a_, { a_, __ }, ___ ] ] := checkbox @ False;
boxToString[ CheckboxBox[ b_, { _, b_, ___ }, ___ ] ] := checkbox @ True;
boxToString[ CheckboxBox[ True, ___ ] ] := checkbox @ True;
boxToString[ CheckboxBox[ False, ___ ] ] := checkbox @ False;
boxToString[ CheckboxBox[ ___ ] ] := checkbox @ None;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*checkbox*)
checkbox // beginDefinition;
checkbox[ True  ] := (needsBasePrompt["Checkboxes"]; "[\[Checkmark]]");
checkbox[ False ] := (needsBasePrompt["Checkboxes"]; "[ ]");
checkbox[ None  ] := (needsBasePrompt["CheckboxesIndeterminate"]; "[-]");
checkbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Ignored Patterns*)
boxToString[ $$ignoredBox ] := "";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Chatbook Text Resources*)
boxToString[ DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "Close" ][ ___ ], ___ ] ] :=
    "";

boxToString[ DynamicBox[ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", name_String ], _ ], ___ ] ] :=
    With[ { str = trRaw @ name }, str /; StringQ @ str ];

(* A `trTemplate` label, filled in with the English text: *)
boxToString[
    DynamicBox[ ToBoxes[ _Function[ name_String, rules_List, FrontEndResource[ "ChatbookStrings", name_String ] ], _ ], ___ ]
] := With[ { str = trPaclet @ name },
    StringJoin @ MapIndexed[
        If[ EvenQ @ First @ #2, templateSlotString @ Replace[ #1, Append[ rules, _ -> "" ] ], #1 ] &,
        StringSplit[ str, "`", All ]
    ] /; StringQ @ str
];

templateSlotString[ s_String ] := s;
templateSlotString[ Style[ s_String, ___ ] ] := s;
templateSlotString[ expr_ ] := boxToString @ ToBoxes @ expr;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Other FE Resources*)
boxToString[ DynamicBox[ (FEPrivate`FrontEndResource|FrontEndResource)[ "FEBitmaps", "IconizeEllipsis" ] ] ] :=
    "...";

boxToString[
    DynamicBox[ (FEPrivate`FrontEndResource|FrontEndResource)[ type: "FEBitmaps"|"WABitmaps", name_String ], ___ ]
] := boxToString @ feResource[ type, name ];

boxToString[
    DynamicBox[ FEPrivate`FrontEndResource[ "FEExpressions", "ChoiceButtonsOrder" ][ buttons: { ___ } ], ___ ]
] := boxToString @ RowBox @ Riffle[ buttons, " " ];

boxToString[ DynamicBox[ FEPrivate`FrontEndResourceString[ "okButtonText" ], ___ ] ] :=
    "OK";

boxToString[ DynamicBox[ FEPrivate`FrontEndResourceString[ "cancelButtonText" ], ___ ] ] :=
    "Cancel";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*feResource*)
feResource // beginDefinition;
feResource[ type_String, name_String ] := feResource[ type, name ] = FrontEndResource[ type, name ];
feResource // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Other*)
boxToString[ Cell[ _, "ObjectNameTranslation", ___ ] ] := "";

boxToString[ ProgressIndicatorBox[ args___ ] ] :=
    inputFormString @ Unevaluated @ ProgressIndicator @ args;

boxToString[ PaneSelectorBox[ { ___, "Light" -> box_, ___ }, Dynamic[ AbsoluteCurrentValue @ LightDark, ___ ] ] ] :=
    boxToString @ box;

boxToString[ PaneSelectorBox[ { ___, False -> b_, ___ }, Dynamic[ CurrentValue[ "MouseOver" ], ___ ], ___ ] ] :=
    boxToString @ b;

boxToString[ (h: $$controlBox)[ args___ ] ] :=
    With[ { head = Symbol @ StringDelete[ ToString @ h, "Box"~~EndOfString ] },
        inputFormString @ Unevaluated @ head @ args
    ];

boxToString[ RotationBox[ box_, ___, BoxRotation -> r_, ___ ] ] :=
    StringJoin[ "Rotate[", boxToString @ box, ", ", inputFormString @ Unevaluated @ r, "]" ];

boxToString[ DynamicBox[ ToBoxes[ expr_, StandardForm ], ___ ] ] :=
    inputFormString @ Dynamic @ expr;

boxToString[ DynamicBox[ ToBoxes[ expr_ ], ___ ] ] :=
    inputFormString @ Dynamic @ expr;

boxToString[ DynamicBox[ If[ CurrentValue[ "MouseOver" ], a_, b_ ], ___ ] ] :=
    boxToString @ b;

boxToString[ DynamicWrapperBox[ box_, ___ ] ] :=
    boxToString @ box;

(* An image in a formatted response is its image link (an expression URI, or the URL of a web image), which needs no new
   URI: *)
boxToString[
    TagBox[ _, "MarkdownImage", ___, TaggingRules -> KeyValuePattern[ "CellToStringData" -> string_String ], ___ ]
] := (needsExpressionURIRule @ string; string);

boxToString[ BoxData[ boxes_List, ___ ] ] :=
    With[ { strings = boxToString /@ DeleteCases[ boxes, "\n" ] },
        StringRiffle[ strings, "\n" ] /; AllTrue[ strings, StringQ ]
    ];

boxToString[ BoxData[ boxes_, ___ ] ] :=
    boxToString @ boxes;

boxToString[ GraphicsData[ "CompressedBitmap"|"PostScript", ___ ] ] :=
    "Image[...]";

boxToString[ list_List ] :=
    With[ { strings = boxToString /@ list },
        StringJoin @ strings /; AllTrue[ strings, StringQ ]
    ];

boxToString[ cell: Cell[ a_, ___ ] ] :=
    Block[
        {
            $showStringCharacters = showStringCharactersQ @ cell,
            $escapeMarkdown       = escapeMarkdownCharactersQ @ cell,
            $unescapeWhitespace   = unescapeWhitespaceQ @ cell
        },
        boxToString @ a
    ];

boxToString[ InterpretationBox[ _, expr_, ___ ] ] := Quiet[
    With[ { held = replaceCellContext @ HoldComplete @ expr },
        needsBasePrompt[ "WolframLanguage" ];
        Replace[ held, HoldComplete[ e_ ] :> truncateString @ inputFormString @ Unevaluated @ e ]
    ],
    Rule::rhs
];

boxToString[ Cell[ TextData @ { _, _, text_String, _, Cell[ _, "ExampleCount", ___ ] }, ___ ] ] :=
    boxToString @ text;

boxToString[ DynamicModuleBox[
    _,
    TagBox[
        Cell[
            BoxData[
                TagBox[
                    _,
                    "MarkdownImage",
                    ___,
                    TaggingRules -> Association @ OrderlessPatternSequence[ "CellToStringData" -> str_String, ___ ]
                ],
                ___
            ],
            __
        ],
        ___
    ],
    ___
] ] := (needsExpressionURIRule @ str; str);

boxToString[ DynamicModuleBox[
    _,
    box_,
    ___,
    TaggingRules -> Association @ OrderlessPatternSequence[
        "CellToStringType" -> "InlineInteractiveCodeCell",
        "CodeLanguage"     -> lang_String,
        ___
    ],
    ___
] ] := Block[ { $escapeMarkdown = False }, "```" <> lang <> "\n" <> boxToString @ box <> "\n```" ];

boxToString[ Cell[
    box_,
    ___,
    TaggingRules -> Association @ OrderlessPatternSequence[
        "CellToStringType" -> "InlineCodeCell",
        "CodeLanguage"     -> lang_String,
        ___
    ],
    ___
] ] := Block[ { $escapeMarkdown = False }, "```" <> lang <> "\n" <> boxToString @ box <> "\n```" ];

boxToString[ Cell[ BoxData[ b: TemplateBox[ _, "ChatCodeBlockTemplate" | "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", ___ ], ___ ], "ChatCodeBlock", ___ ] ] :=
    boxToString @ b;

boxToString[ Cell[ BoxData[ boxes_, ___ ], "ChatCodeBlock", ___ ] ] :=
    Module[ { string },
        string = Block[ { $escapeMarkdown = False }, boxToString @ boxes ];
        If[ StringMatchQ[ string, "```" ~~ __ ~~ "```" ], string, "```\n"<>string<>"\n```" ]
    ];

boxToString[ _[
    __,
    TaggingRules -> Association @ OrderlessPatternSequence[ "CellToStringData" -> data_, ___ ],
    ___
] ] := boxToString @ data;

boxToString[ box_TabViewBox ] :=
    With[ { str = makeExpressionString @ box }, str /; StringQ @ str ];

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
boxToString[ DynamicModuleBox[
    { ___, TypeSystem`NestedGrid`PackagePrivate`$state$$ = Association[ ___, "InitialData" -> data_, ___ ], ___ },
    ___
] ] := (
    needsBasePrompt[ "WolframLanguage" ];
    inputFormString @ Unevaluated @ Dataset @ data
);
(* :!CodeAnalysis::EndBlock:: *)

boxToString[ DynamicModuleBox[ a___ ] ] /; ! TrueQ @ $CellToStringDebug := (
    needsBasePrompt[ "ConversionLargeOutputs" ];
    "DynamicModule[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]"
);

boxToString[ CounterBox[ args__String ] ] :=
    "\\!\\(\\*CounterBox[\"" <> StringRiffle[ { args }, "\", \"" ] <> "\"]\\)";

boxToString[ ValueBox[ args__String ] ] :=
    "\\!\\(\\*ValueBox[\"" <> StringRiffle[ { args }, "\", \"" ] <> "\"]\\)";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Unhandled TemplateBoxes*)
boxToString[ box: TemplateBox[ args_, ___ ] ] :=
    With[ { f = getTemplateBoxFunction @ box },
        boxToString @ applyTemplateBoxDisplayFunction[ f, args ] /; ! MissingQ @ f
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*getTemplateBoxFunction*)
getTemplateBoxFunction // beginDefinition;
getTemplateBoxFunction[ TemplateBox[ _, "Row", ___, DisplayFunction -> f: Except[ $$unspecified ], ___ ] ] := f;
getTemplateBoxFunction[ TemplateBox[ __, InterpretationFunction -> f: Except[ $$unspecified ], ___ ] ] := f;
getTemplateBoxFunction[ TemplateBox[ __, DisplayFunction -> f: Except[ $$unspecified ], ___ ] ] := f;
getTemplateBoxFunction[ TemplateBox[ _, name_String, ___, InterpretationFunction -> Automatic, ___ ] ] := name;
getTemplateBoxFunction[ TemplateBox[ _, name_String, ___ ] ] := getTemplateBoxFunction @ name;
getTemplateBoxFunction[ name_String ] := Lookup[ $templateBoxCache, name, getTemplateBoxFunction0 @ name ];
getTemplateBoxFunction // endDefinition;


getTemplateBoxFunction0 // beginDefinition;

getTemplateBoxFunction0[ name_String ] :=
    getTemplateBoxFunction0[ name, getTemplateBoxOptions @ name ];

getTemplateBoxFunction0[
    name_,
    KeyValuePattern[ InterpretationFunction|"InterpretationFunction" -> f: Except[ $$unspecified ] ]
] := $templateBoxCache[ name ] = f;

getTemplateBoxFunction0[
    name_,
    KeyValuePattern[ InterpretationFunction|"InterpretationFunction" -> Automatic ]
] := $templateBoxCache[ name ] = name;

getTemplateBoxFunction0[
    name_,
    KeyValuePattern[ DisplayFunction|"DisplayFunction" -> f: Except[ $$unspecified ] ]
] := $templateBoxCache[ name ] = f;

getTemplateBoxFunction0[ name_, _ ] :=
    $templateBoxCache[ name ] = Missing[ "NotFound" ];

getTemplateBoxFunction0 // endDefinition;


$templateBoxCache = <| |>;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*getTemplateBoxOptions*)
getTemplateBoxOptions // beginDefinition;

getTemplateBoxOptions[ id_String ] /; KeyExistsQ[ $templateBoxOptionsCache, id ] :=
    $templateBoxOptionsCache[ id ];

getTemplateBoxOptions[ id_String ] := (
    $templateBoxOptionsCache;
    $templateBoxOptionsCache[ id ] = usingFrontEnd @ CurrentValue @ { StyleDefinitions, id, TemplateBoxOptions }
);

getTemplateBoxOptions // endDefinition;


$templateBoxOptionsCache :=
    Module[ { file, data },
        file = $thisPaclet[ "AssetLocation", "TemplateBoxOptions" ];
        data = If[ FileExistsQ @ file, Developer`ReadWXFFile @ file, <| |> ];
        If[ ! AssociationQ @ data, data = <| |> ];
        If[ TrueQ @ Wolfram`ChatbookInternal`$BuildingMX,
            data,
            $templateBoxOptionsCache = data
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*applyTemplateBoxDisplayFunction*)
applyTemplateBoxDisplayFunction // beginDefinition;

applyTemplateBoxDisplayFunction[ f_, TemplateBox[ args_, ___ ] ] :=
    applyTemplateBoxDisplayFunction[ f, args ];

applyTemplateBoxDisplayFunction[ f_String, a_List ] :=
    f <> "[" <> StringRiffle[ boxToString /@ a, ", " ] <> "]";

applyTemplateBoxDisplayFunction[ f0_, { args___ } ] :=
    Module[ { n, f },
        n = Length @ HoldComplete @ args;
        f = ReplaceRepeated[
            ReplaceAll[
                f0,
                {
                    TemplateSlotSequence[ { a_Integer, b_Integer }, riffle_ ] :>
                        RuleCondition[ sequence @@ Riffle[ Slot /@ Range[ a, b ], riffle ] ],
                    TemplateSlotSequence[ a_Integer, riffle_ ] :>
                        RuleCondition[ sequence @@ Riffle[ Slot /@ Range[ a, n ], riffle ] ]
                }
            ],
            {
                h_[ c___, sequence[ d___ ], e___ ] :> h[ c, d, e ],
                sequence[ d___ ] :> d
            }
        ];
        f @ args
    ];

applyTemplateBoxDisplayFunction[ f_, args___ ] :=
    f @ args;

applyTemplateBoxDisplayFunction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Other Ignored/Skipped*)
boxToString[ FormBox[ box_, ___ ] ] := boxToString @ box;
boxToString[ $stringStripHeads[ a_, ___ ] ] := boxToString @ a;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Hacks*)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
boxToString[ HoldPattern @ DocuTools`Private`StylizeTemplatePart[ box_ ] ] := boxToString @ box;
(* :!CodeAnalysis::EndBlock:: *)

(* Some system model related boxes have raw values: *)
$$rawSymbol = Alternatives[ None, Automatic, StateSpaceModel, True, False, $Failed ];
boxToString[ sym: $$rawSymbol ] := ToString @ sym;
boxToString[ sym_Symbol ] /; AtomQ @ sym && Context @ sym === "$CellContext`" := SymbolName @ sym;
boxToString[ n_? NumberQ ] := ToString @ n;
boxToString[ HoldPattern @ BoxData[ ] ] := "";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*FE Failure Modes*)
e: boxToString[ (DefaultStyleDefinitions -> "Default.nb") | Function[ _ ] | (ScreenRectangle -> _) ] :=
    throwInternalFailure[ e, "BadFrontEndState" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*Missing Definition*)
boxToString[ a___ ] := (
    $unhandledBoxFunction @ a;
    If[ TrueQ @ $CellToStringDebug, Internal`StuffBag[ $fasterCellToStringFailBag, HoldComplete @ a ] ];
    If[ TrueQ @ $catchingStringFail, Throw[ $Failed, $stringFail ], "" ]
);

$fasterCellToStringFailBag := $fasterCellToStringFailBag = Internal`Bag[ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*slowCellToString*)
slowCellToString // SetFallthroughError;

slowCellToString[ cell_Cell ] :=
    Module[ { format, plain, string },

        format = If[ TrueQ @ $showStringCharacters, "InputText", "PlainText" ];
        plain  = Quiet @ usingFrontEnd @ FrontEndExecute @ FrontEnd`ExportPacket[ cell, format ];
        string = Replace[ plain, { { s_String? StringQ, ___ } :> s, ___ :> $Failed } ];

        If[ StringQ @ string,
            truncateString @ StringReplace[ StringTrim @ string, $exportPacketStringReplacements ],
            $Failed
        ]
    ];

slowCellToString[ boxes_BoxData ] := slowCellToString @ Cell @ boxes;
slowCellToString[ text_TextData ] := Block[ { $showStringCharacters = False }, slowCellToString @ Cell @ text ];
slowCellToString[ text_String   ] := slowCellToString @ TextData @ text;
slowCellToString[ boxes_        ] := slowCellToString @ BoxData @ boxes;


$exportPacketStringReplacements = {
    "\r\n" -> "\n",
    "CompressedData[\"" ~~ s: Except[ "\"" ].. ~~ "\"]" :>
        "CompressedData[\"" <> truncateString[ StringDelete[ s, Whitespace ], 8 ] <> "\"]"
};

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Additional Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*needsExpressionURIRule*)
(* A string from the history that has an expression URI needs the rule for them. Web images (e.g. https links) and the
   rest of a tool's result don't: *)
needsExpressionURIRule // beginDefinition;
needsExpressionURIRule[ string_String ] :=
    If[ StringContainsQ[ string, "://content-" ], needsBasePrompt[ "ExpressionURIs" ] ];
needsExpressionURIRule // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inputFormString*)
inputFormString // SetFallthroughError;

inputFormString[ expr: h_[ args___ ], opts: OptionsPattern[ ] ] /;
    ByteCount @ Unevaluated @ expr > $maxInputFormByteCount :=
        StringJoin[
            inputFormString @ Unevaluated @ h,
            "[\[LeftSkeleton]", ToString @ Length @ HoldComplete @ args, "\[RightSkeleton]]"
        ];

(* Output cells are cut to $maxOutputCellStringLength anyway, so in them the string of a Tabular or a TabView larger
   than $minTotalWidthByteCount, or of any other expression larger than $maxInputFormByteCount (one that the definition
   above doesn't shorten because it is atomic, e.g. a NumericArray), is built no longer than that: TotalWidth puts <<n>>
   in place of the parts that don't fit (#2042). At any width shorter than the whole string, TotalWidth drops short
   middle parts at every level (e.g. the dimensions of a SparseArray, the MessageParameters of a Failure, the keys of a
   Dataset after the first), so other expressions keep the start and the end of the whole string. A width too small
   for the head of the expression gives "-toobig-" or "" (Format::toobig), and then the whole string is built: *)
inputFormString[ expr_, opts: OptionsPattern[ ] ] /;
    $inputFormTotalWidth < Infinity && ByteCount @ Unevaluated @ expr > If[
        MatchQ[ Unevaluated @ expr, _Tabular | _TabView ],
        $minTotalWidthByteCount,
        $maxInputFormByteCount
    ] :=
    Replace[
        Quiet[
            Check[
                toInputFormString[ Unevaluated @ expr, opts, TotalWidth -> $inputFormTotalWidth ],
                $Failed,
                Format::toobig
            ],
            Format::toobig
        ],
        $Failed :> toInputFormString[ Unevaluated @ expr, opts ]
    ];

inputFormString[ expr_, opts: OptionsPattern[ ] ] :=
    toInputFormString[ Unevaluated @ expr, opts ];


toInputFormString // SetFallthroughError;

toInputFormString[ expr_, opts___ ] := StringReplace[
    ToString[ Unevaluated @ expr,
              InputForm,
              opts,
              PageWidth         -> $cellPageWidth,
              CharacterEncoding -> $cellCharacterEncoding
    ],
    $inputFormReplacements
];

$inputFormReplacements = {
    "CompressedData[\"" ~~ s: Except[ "\"" ].. ~~ "\"]" :>
        "CompressedData[\"\[LeftSkeleton]" <> ToString @ StringLength @ s <> "\[RightSkeleton]\"]",
    "$CellContext`" -> ""
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serializeLightDarkSwitched*)
serializeLightDarkSwitched // beginDefinition;

serializeLightDarkSwitched[ KeyValuePattern @ { "light" -> light_, "dark" -> dark_ } ] :=
    inputFormString @ LightDarkSwitched[ light, dark ];

serializeLightDarkSwitched[ KeyValuePattern[ "light" -> light_ ] ] :=
    inputFormString @ LightDarkSwitched[ light ];

serializeLightDarkSwitched // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serializeThemeColor*)
serializeThemeColor // beginDefinition;

serializeThemeColor[ KeyValuePattern[ "name" -> name_ ] ] :=
    inputFormString @ ThemeColor[ name ];

serializeThemeColor[ KeyValuePattern @ { "frac1" -> f1_, "name1" -> n1_, "frac2" -> f2_, "name2" -> n2_ } ] :=
    inputFormString @ ThemeColor[ { f1 -> n1, f2 -> n2 } ];

serializeThemeColor // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeExpressionString*)
makeExpressionString // beginDefinition;

(* Keyed by a hash, so that the caches don't keep the boxes, together with the settings that inputFormString uses. The
   width only changes the strings of large boxes, but it is in every key: checking the size of each box would cost
   about a microsecond per box on every request, while a box seen at a new width is only built again once: *)
makeExpressionString[ box_ ] :=
    With[ { key = Hash @ { box, $cellPageWidth, $cellCharacterEncoding, $inputFormTotalWidth } },
        Lookup[
            $expressionStringCache,
            key,
            Lookup[ $longExpressionStringCache, key, cacheExpressionString[ key, makeExpressionString0 @ box ] ]
        ]
    ];

makeExpressionString // endDefinition;

(* The chat history and the notebook context are serialized again for each request, so the cache has room for many more
   boxes than a request usually has (one output can have hundreds of Quantity boxes). Most strings are short, but some
   (a Tabular or a TabView of graphics) can be hundreds of KB, so long strings go to a smaller cache: *)
$expressionStringCache            = <| |>;
$maxExpressionStringCacheSize     = 5000;
$longExpressionStringCache        = <| |>;
$maxLongExpressionStringCacheSize = 50;
$maxShortExpressionStringLength   = 2^14;


cacheExpressionString // beginDefinition;

cacheExpressionString[ key_, string_String ] /; StringLength @ string > $maxShortExpressionStringLength :=
    addToCache[ $longExpressionStringCache, $maxLongExpressionStringCacheSize, key, string ];

cacheExpressionString[ key_, value_ ] :=
    addToCache[ $expressionStringCache, $maxExpressionStringCacheSize, key, value ];

cacheExpressionString // endDefinition;


makeExpressionString0 // beginDefinition;

makeExpressionString0[ box_ ] :=
    makeExpressionString0[ box, Quiet @ ToExpression[ box, StandardForm, HoldComplete ] ];

makeExpressionString0[ _, HoldComplete[ e_ ] ] :=
    inputFormString @ Unevaluated @ e;

makeExpressionString0[ box_, $Failed ] :=
    With[ { expr = Quiet @ MakeExpression @ box },
        makeExpressionString0[ box, expr ] /; ! FailureQ @ expr
    ];

makeExpressionString0[ _, _ ] :=
    $Failed;

makeExpressionString0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeGraphicsString*)
makeGraphicsString // SetFallthroughError;

makeGraphicsString[ DynamicBox[ import_FEPrivate`ImportImage, ___ ] ] :=
    ToString[ RawBoxes @ DynamicBox @ import, StandardForm ];

makeGraphicsString[ gfx_ ] := makeGraphicsString[ gfx, makeGraphicsExpression @ gfx ];

makeGraphicsString[ gfx_, HoldComplete[ expr: _Graphics|_Graphics3D|_Image|_Image3D|_Graph ] ] :=
    StringReplace[ inputFormString @ Unevaluated @ expr, "\r\n" -> "\n" ];

makeGraphicsString[
    GraphicsBox[
        NamespaceBox[ "NetworkGraphics", DynamicModuleBox[ { ___, _ = HoldComplete @ Graph[ a___ ], ___ }, ___ ] ],
        ___
    ],
    _
] := "Graph[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]";

makeGraphicsString[ GraphicsBox[ a___ ], _ ] :=
    "Graphics[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]";

makeGraphicsString[ Graphics3DBox[ a___ ], _ ] :=
    "Graphics3D[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]";

makeGraphicsString[ RasterBox[ a___ ], _ ] :=
    "Image[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]";

makeGraphicsString[ Raster3DBox[ a___ ], _ ] :=
    "Image3D[\[LeftSkeleton]" <> ToString @ Length @ HoldComplete @ a <> "\[RightSkeleton]]";

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeGraphicsExpression*)
makeGraphicsExpression // SetFallthroughError;
makeGraphicsExpression[ gfx_ ] /; ByteCount @ gfx > $maxBoxSizeForImages := $Failed;
makeGraphicsExpression[ gfx_ ] := Quiet @ Check[ ToExpression[ gfx, StandardForm, HoldComplete ], $Failed ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*sowMessageData*)
sowMessageData[ { _, _, _, _, line_Integer, counter_Integer, session_Integer, __ } ] /; $includeStackTrace :=
    With[ { stack = MessageMenu`MessageStackList[ line, counter, session ] },
        Sow[ stack, $messageStack ] /; MatchQ[ stack, { (_HoldForm|_HoldCompleteForm).. } ]
    ];

sowMessageData[ ___ ] := Null;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*showStringCharactersQ*)
showStringCharactersQ[ Cell[ __, "TextTableForm", ___ ] ] := False;
showStringCharactersQ[ Cell[ __, "MoreInfoText", ___ ] ] := False;
showStringCharactersQ[ Cell[ _, OptionsPattern[ ] ] ] := TrueQ @ $showStringCharacters;
showStringCharactersQ[ ___ ] := True;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*escapeMarkdownCharactersQ*)
escapeMarkdownCharactersQ[ Cell[ __, "TextTableForm", ___ ] ] := False;
escapeMarkdownCharactersQ[ cell_? codeBlockQ ] := False;
escapeMarkdownCharactersQ[ Cell[ _BoxData, ___ ] ] := False;
escapeMarkdownCharactersQ[ ___ ] := True;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*unescapeWhitespaceQ*)
unescapeWhitespaceQ[ Cell[ __, $$outputStyle | "EchoTiming" | "EchoBefore" | "EchoAfter", ___ ] ] := True;
unescapeWhitespaceQ[ ___ ] := TrueQ @ $unescapeWhitespace;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*truncateString*)
truncateString // beginDefinition;
truncateString[ str_String? truncatedTableStringQ ] := str;
truncateString[ str_String ] := truncateString[ str, $maxOutputCellStringLength ];
truncateString[ str_String, Automatic ] := truncateString[ str, $defaultMaxOutputCellStringLength ];
truncateString[ str_String, max: $$size ] :=
    With[ { cut = stringTrimMiddle[ str, max ] },
        If[ cut =!= str, $cellTruncated = True ];
        cut
    ];
truncateString[ other_ ] := other;
truncateString[ other_, _Integer ] := other;
truncateString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*outputTotalWidth*)
outputTotalWidth // beginDefinition;
outputTotalWidth[ Automatic ] := $defaultMaxOutputCellStringLength;
(* TotalWidth has to be a positive integer or Infinity: *)
outputTotalWidth[ max: $$size ] := Max[ 1, Ceiling @ max ];
outputTotalWidth // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*truncatedTableStringQ*)
truncatedTableStringQ // beginDefinition;

truncatedTableStringQ[ str_String ] := TrueQ @ And[
    StringStartsQ[ str, "|" ],
    StringMatchQ[
        str,
        StringExpression[
            Shortest[ ("| " ~~ Except[ "\n" ].. ~~ " |\n").. ],
            "\[LeftSkeleton]" ~~ ("one row removed" | (DigitCharacter.. ~~ " rows removed")) ~~ "\[RightSkeleton]\n",
            Shortest[ ("| " ~~ Except[ "\n" ].. ~~ " |" ~~ ("\n"|EndOfString))... ]
        ]
    ]
];

truncatedTableStringQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*stackFrameString*)
stackFrameString // beginDefinition;
stackFrameString // Attributes = { HoldAllComplete };
stackFrameString[ expr_ ] := stringTrimMiddle[ inputFormString[ Unevaluated @ expr, PageWidth -> Infinity ], 160 ];
stackFrameString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*escapeMarkdownString*)
escapeMarkdownString // SetFallthroughError;
escapeMarkdownString[ text_String ] := Block[ { $escapeMarkdown = True }, escapeMarkdownCharacters @ text ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*escapeMarkdownCharacters*)
escapeMarkdownCharacters // SetFallthroughError;
escapeMarkdownCharacters[ text_ ] /; ! TrueQ @ $escapeMarkdown := text;
escapeMarkdownCharacters[ text_String ] := StringReplace[ text, $markdownReplacements ];
escapeMarkdownCharacters[ TextData[ text_ ] ] := escapeMarkdownCharacters @ text;
escapeMarkdownCharacters[ text_List ] := escapeMarkdownCharacters /@ text;
escapeMarkdownCharacters[ text_ ] := text;

$escapeMarkdown = False;

$markdownReplacements = Flatten @ {
    (* Underscores only mark emphasis at word boundaries (see $stringFormatRules in Formatting/Rules.wl), so
       underscores inside words aren't escaped: *)
    "\\_" -> "\\_",
    (WordBoundary ~~ u: "_"..) | (u: "_".. ~~ WordBoundary) :> StringReplace[ u, "_" -> "\\_" ],
    { "\\" <> # -> "\\" <> #, # -> "\\" <> # } & /@ DeleteCases[ $escapedMarkdownCharacters, "_" ]
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*docSearchResultString*)
docSearchResultString // ClearAll;

docSearchResultString[ query_String ] /; $CurrentCell =!= True := "";

docSearchResultString[ query_String ] := Enclose[
    Module[ { search },
        search = ConfirmMatch[ documentationSearchAPI @ query, { __String } ];
        StringJoin[
            "BEGIN_SEARCH_RESULTS\n",
            StringRiffle[ search, "\n" ],
            "\nEND_SEARCH_RESULTS"
        ]
    ],
    $noDocSearchResultsString &
];


docSearchResultString[ other_ ] :=
    With[ { str = cellToString @ other }, documentationSearchAPI @ str /; StringQ @ str ];

docSearchResultString[ ___ ] := $noDocSearchResultsString;


documentationSearchAPI[ query_String ] /; $localDocSearch := documentationSearchAPI[ query ] =
    Module[ { result },
        Needs[ "DocumentationSearch`" -> None ];
        result = Association @ DocumentationSearch`SearchDocumentation[
            query,
            "MetaData" -> { "Title", "URI", "ShortenedSummary", "Score" },
            "Limit"    -> 5
        ];
        makeSearchResultString /@ Cases[
            result[ "Matches" ],
            { title_, uri_String, summary_, score_ } :>
                { title, "paclet:"<>StringTrim[ uri, "paclet:" ], summary, score }
        ]
    ];

documentationSearchAPI[ query_String ] := documentationSearchAPI[ query ] =
    Module[ { resp, flat, items, main },

        resp = URLExecute[
            "https://reference.wolframcloud.com/search-api/search.json",
            {
                "query"           -> query,
                "limit"           -> "5",
                "disableSpelling" -> "true",
                "fields"          -> "title,summary,url,label",
                "collection"      -> "blogs,demonstrations,documentation10,mathworld,resources,wa_products"
            },
            "RawJSON"
        ];

        flat = Take[
            ReverseSortBy[ Flatten @ Values @ KeyTake[ resp[ "results" ], resp[ "sortOrder" ] ], #score & ],
            UpTo[ 5 ]
        ];

        items = Select[ flat, #score > 1 & ];

        main = Replace[ resp[ "adResult" ], { as_Association :> makeSearchResultString @ as, _ :> Nothing } ];

        makeSearchResultString /@ Prepend[ items, main ]
    ];


makeSearchResultString // ClearAll;

makeSearchResultString[ { title_, uri_String, summary_, score_ } ] :=
    TemplateApply[
        "* [`1`](`2`) - (score: `4`) `3`",
        { title, uri, summary, score }
    ];


makeSearchResultString[ KeyValuePattern[ "ad" -> True ] ] := Nothing;

makeSearchResultString[ KeyValuePattern @ { "fields" -> fields_Association, "score" -> score_ } ] :=
    makeSearchResultString @ Replace[
        Append[ fields, "score" -> score ],
        { s_String, ___ } :> s,
        { 1 }
    ];


makeSearchResultString[ KeyValuePattern @ {
    "summary" -> summary_String,
    "title"   -> name_String,
    "label"   -> "Built-in Symbol"|"Entity Type"|"Featured Example"|"Guide"|"Import/Export Format"|"Tech Note",
    "uri"     -> uri_String,
    "score"   -> score_
} ] := TemplateApply[
    "* [`1`](`2`) - (score: `4`) `3`",
    { name, "paclet:"<>StringTrim[ uri, "paclet:" ], summary, score }
];

makeSearchResultString[ KeyValuePattern @ {
    "summary" -> summary_String,
    "title"   -> name_String,
    "url"     -> url_String,
    "score"   -> score_
} ] := TemplateApply[ "* [`1`](`2`) - (score: `4`) `3`", { name, url, summary, score } ];


makeSearchResultString[ as_ ] := ToString[ as, InputForm ];

$noDocSearchResultsString = "BEGIN_DOCUMENTATION_SEARCH_RESULTS\n(no results found)\nEND_DOCUMENTATION_SEARCH_RESULTS";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cell Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeBlockQ*)
codeBlockQ // beginDefinition;
codeBlockQ[ Cell[ _, OptionsPattern[ ] ] ] := False;
codeBlockQ[ Cell[ __, $$noCodeBlockStyle, ___ ] ] := False;
codeBlockQ[ Cell[ __, "Program", ___ ] ] := True;
codeBlockQ[ Cell[ __, CellTags -> { ___, "CheckboxCell", ___ }, ___ ] ] := False;
codeBlockQ[ Cell[ BoxData[ _GridBox, ___ ], ___ ] ] := False;
codeBlockQ[ Cell[ BoxData[ GraphicsBox[ TagBox[ _RasterBox, ___ ], ___ ], ___ ], "Input", ___ ] ] := False;
codeBlockQ[ Cell[ _BoxData, ___ ] ] := True;
codeBlockQ[ _ ] := False;
codeBlockQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeBlockLanguage*)
codeBlockLanguage // beginDefinition;
codeBlockLanguage[ Cell[ __, "Input"|"Output"|"Code", ___ ] ] := "wl";
codeBlockLanguage[ Cell[ _BoxData, ___ ] ] := "wl";
codeBlockLanguage[ ___ ] := "";
codeBlockLanguage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellScan*)
cellScan // SetFallthroughError;
cellScan[ f_, Notebook[ cells_, opts___ ] ] := cellScan[ f, cells ];
cellScan[ f_, cells_List ] := Scan[ cellScan[ f, # ] &, cells ];
cellScan[ f_, Cell[ CellGroupData[ cells_, _ ], ___ ] ] := cellScan[ f, cells ];
cellScan[ f_, cell_Cell ] := (f @ cell; Null);
cellScan[ ___ ] := Null;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*cellFlatten*)
cellFlatten // SetFallthroughError;

cellFlatten[ cells_ ] :=
    Module[ { bag },
        bag = Internal`Bag[ ];
        cellScan[ Internal`StuffBag[ bag, # ] &, cells ];
        Internal`BagPart[ bag, All ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Backwards Compatibility*)

(* The resource function ExportMarkdownString depends on CellToString in the original context: *)
Wolfram`Chatbook`Serialization`CellToString = CellToString;
(* https://resources.wolframcloud.com/FunctionRepository/resources/ExportMarkdownString *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Load Files*)
(* The cell syntax beyond the cell tag (docs/cell-syntax.md): the exact bodies of cells, and cellsFromString, which
   reads the syntax. The files share this context, and use its patterns while they load: *)
Get[ "Wolfram`Chatbook`CellSyntax`ExactBodies`"     ];
Get[ "Wolfram`Chatbook`CellSyntax`CellsFromString`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
