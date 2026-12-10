(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`Common`"    ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Config*)
$customToolFormatter = None;
$dynamicImageScale   = 0.25;
$maxImageSize        = 800;
$maxDynamicImageSize = Ceiling[ $maxImageSize * $dynamicImageScale ];

$wlCodeString = Longest @ Alternatives[
    "Wolfram Language",
    "Wolfram_Language_Evaluator",
    "Wolfram_Language",
    "WolframLanguage",
    "Wolfram",
    "Mathematica",
    "WL"
];

$resultCellCache         = <| |>;
$staticCodeBlockCache    = <| |>;
$useStaticCodeBlockCache = False;
$trimTextDataEnds        = True;
$pendingToolCall         = False;
$streamingToolCallOpen   = None;
$streamingToolCallShown  = False;

(* When True, \[FreeformPrompt] inputs are formatted without a Wolfram|Alpha call, as they are while streaming: *)
$useFastNLInputFormatting = False;

sectionStyle[ 1 ] := "Title";
sectionStyle[ 2 ] := "Section";
sectionStyle[ 3 ] := "Subsection";
sectionStyle[ 4 ] := "Subsubsection";
sectionStyle[ 5 ] := "Subsubsubsection";
sectionStyle[ _ ] := "Subsubsubsubsection";

$externalLanguages = {
    "Java",
    "Julia",
    "Jupyter",
    "NodeJS",
    "Octave",
    "Python",
    "R",
    "Ruby",
    "Shell",
    "SQL-JDBC",
    "SQL",
    "SQLite"
};

$$externalLanguage = Alternatives @@ $externalLanguages;

$externalLanguageRules = Replace[
    Flatten @ {
        "JS"         -> "NodeJS",
        "Javascript" -> "NodeJS",
        "NPM"        -> "NodeJS",
        "Node"       -> "NodeJS",
        "Bash"       -> "Shell",
        "SH"         -> "Shell",
        Cases[ $externalLanguages, lang_ :> (lang -> lang) ]
    },
    HoldPattern[ lhs_ -> rhs_ ] :> (StartOfString~~lhs~~EndOfString -> rhs),
    { 1 }
];

$chatGeneratedCellTag = "ChatGeneratedCell";

$simpleToolMethod := $ChatHandlerData[ "ChatNotebookSettings", "ToolMethod" ] === "Simple";

$autoOperatorRenderings = <|
    "|->" -> "\[Function]",
    "->"  -> "\[Rule]",
    ":>"  -> "\[RuleDelayed]",
    "<="  -> "\[LessEqual]",
    ">="  -> "\[GreaterEqual]",
    "!="  -> "\[NotEqual]",
    "=="  -> "\[Equal]",
    "<->" -> "\[TwoWayRule]",
    "[["  -> "\[LeftDoubleBracket]",
    "]]"  -> "\[RightDoubleBracket]",
    "<|"  -> "\[LeftAssociation]",
    "|>"  -> "\[RightAssociation]"
 |>;

 $expressionURIPlaceholder = "\[LeftSkeleton]\[Ellipsis]\[RightSkeleton]";
 $freeformPromptBox        = StyleBox[ "\[FreeformPrompt]", FontColor -> LightDarkSwitched[ RGBColor[ "#FF6F00" ], RGBColor[ "#FF7B28" ] ], FontSize -> 9 ];


 $delimiterCell = Cell[
    BoxData @ TagBox[
        GridBox[
            { { TemplateBox[ { 0 }, "Spacer1" ] }, { TemplateBox[ { 0 }, "Spacer1" ] } },
            AutoDelete      -> False,
            GridBoxDividers -> { "Columns" -> { False, { True }, False }, "Rows" -> { False, { True }, False } },
            GridBoxItemSize -> { "Columns" -> { { Fit } }, "Rows" -> { { Automatic } } },
            FrameStyle      -> Directive[ color @ "Gray80_49", AbsoluteThickness[ 1 ] ]
        ],
        "Grid"
    ],
    "MarkdownDelimiter",
    Background           -> None,
    ShowStringCharacters -> False
];

(* ::**************************************************************************************************************:: *)
 (* ::Section::Closed:: *)
 (*StringToBoxes*)
StringToBoxes // beginDefinition;
StringToBoxes[ string_String? StringQ ] := catchAlways[ stringToBoxes @ string, StringToBoxes ];
StringToBoxes[ string_String? StringQ, "WL" ] := catchAlways[ wlStringToBoxes @ string, StringToBoxes ];
StringToBoxes // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*CachedBoxes*)
CachedBoxes // beginDefinition;
CachedBoxes[ expr_ ] := catchMine @ cachedBoxes @ Unevaluated @ expr;
CachedBoxes // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*DisplayBase64Boxes*)
DisplayBase64Boxes // beginDefinition;
DisplayBase64Boxes[ b64_String ] := catchMine @ displayBase64Boxes @ b64;
DisplayBase64Boxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat Output Formatting*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*FormatChatOutput*)
FormatChatOutput // beginDefinition;

FormatChatOutput[ output_ ] :=
    FormatChatOutput[ output, <| "Status" -> If[ TrueQ @ $dynamicText, "Streaming", "Finished" ] |> ];

FormatChatOutput[ output_, as_Association ] :=
    formatChatOutput[ output, Lookup[ as, "Status", "Finished" ] ];

FormatChatOutput // endDefinition;
(* TODO: actual error handling for invalid arguments *)

formatChatOutput // beginDefinition;

formatChatOutput[ output: $$progressIndicator, _ ] :=
    output;

formatChatOutput[ output_, "Waiting" ] :=
    ProgressIndicator[ Appearance -> "Percolate" ];

formatChatOutput[ output_String, "Streaming" ] :=
    Block[ { $dynamicText = True }, RawBoxes @ Cell @ TextData @ reformatTextData @ output ];

formatChatOutput[ output_String, "Finished" ] :=
    Block[ { $dynamicText = False }, RawBoxes @ Cell @ TextData @ reformatTextData @ output ];

formatChatOutput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*FormatToolCall*)
FormatToolCall // beginDefinition;

FormatToolCall[ string_String, parsed_ ] :=
    FormatToolCall[ string, parsed, <| "Status" -> If[ TrueQ @ $dynamicText, "Streaming", "Finished" ] |> ];

FormatToolCall[ string_String, parsed_, info_Association ] :=
    formatToolCall[ string, parsed, Lookup[ info, "Status", "Finished" ] ];

FormatToolCall // endDefinition;


formatToolCall // beginDefinition;

formatToolCall[ string_String, parsed_, "Streaming" ] :=
    Block[ { $dynamicText = True }, formatToolCall0[ string, parsed ] ];

formatToolCall[ string_String, parsed_, "Finished" ] :=
    Block[ { $dynamicText = False }, formatToolCall0[ string, parsed ] ];

formatToolCall // endDefinition;


formatToolCall0 // beginDefinition;

formatToolCall0[ string_String, as_Association ] := makeToolCallBoxLabel @ as;

formatToolCall0[ string_String, failed_Failure ] := Framed[
    failed,
    Background   -> color @ "Gray100_28",
    BaseStyle    -> "Output",
    FrameMargins -> 10,
    FrameStyle   -> LightDarkSwitched[ GrayLevel[ 0.95 ], GrayLevel[ 0.2914 ] ],
    ImageMargins -> { { 0, 0 }, { 10, 10 } }
];

formatToolCall0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Untrusted Content*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*neutralizeLinearSyntax*)

(* Text that the formatter shows (the model's answers, tool results such as fetched web pages, an external agent's
   answers) ends up as strings in boxes, and its code is turned into boxes by the front end (reparseBoxStructurePacket).
   The private-use characters U+F7C0 to U+F7CD of the front end's linear syntax would make the front end turn such a
   string into boxes chosen by whoever wrote the text, and their box constructor (U+F7C8) makes it evaluate a box
   expression in the kernel, with any code in it, so they are replaced with U+FFFD in all text that is formatted
   (reformatTextData0, makeInteractiveCodeCell, reparseBoxStructurePacket), in the characters that the formatter makes
   from the text afterwards (HTML entities, TeX), and in what a tool call shows (the model's parameters, the raw tool
   call, toolAutoFormatter's results, the labels made from the parameters). The same backslash sequences typed as text
   (ASCII) are not linear syntax and need nothing. Some genuine text has these characters: results of the sandbox in a
   form such as TraditionalForm, and CellToString of a string or message cell with linear syntax. A model that repeats
   such text in its answer or code now shows U+FFFD and the box text instead of the formatted expression (the tool
   call's own output, formatted by sandboxFormatter from the result, is unchanged). Also used by the ACP window for any
   text from the agent or the repository (acpNeutralizeLinearSyntax). *)
neutralizeLinearSyntax // beginDefinition;

(* A search for each character as a literal string is fast (megabytes are checked in milliseconds); a pattern of
   alternatives would be much slower. *)
neutralizeLinearSyntax[ s_String ] := If[ linearSyntaxQ @ s,
    StringReplace[ s, Alternatives @@ $linearSyntaxCharacters -> "\:fffd" ],
    s
];

(* Any other expression (boxes, a tool's parameters or result) has every string in it replaced: *)
neutralizeLinearSyntax[ expr_ ] := ReplaceAll[
    expr,
    s_String? linearSyntaxQ :> RuleCondition @ neutralizeLinearSyntax @ s
];

neutralizeLinearSyntax // endDefinition;


linearSyntaxQ // beginDefinition;
linearSyntaxQ[ s_String ] := AnyTrue[ $linearSyntaxCharacters, StringContainsQ[ s, # ] & ];
linearSyntaxQ // endDefinition;

$linearSyntaxCharacters = Characters @ FromCharacterCode @ Range[ 63424, 63437 ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withUntrustedContent*)

(* Formats text that comes from an untrusted source (an LLM tool result, an external agent's answer, the notebook
   tools' markdown). For a chat answer the formatter loads and evaluates things that such text must not make it do in
   the user's kernel: it imports markdown images from their URL, file or cloud object (with no time limit), and its
   special forms of Wolfram Language code (formatSpecialBoxes, for code blocks and inline code) query Wolfram|Alpha,
   the resource system and the paclet repository, and evaluate DateObject expressions (whose options can be any code).
   Under this switch, none of that happens: markdown images become links to their sources (untrustedImageLink), except
   expression URIs of this kernel (attachment://, expression://, audio://, video:// or dynamic://, as tool results
   have), which show the expression that $attachments holds, as a chat answer does; code is kept as it is written,
   nothing is imported or looked up online, and HTML entities are not decoded. The caches of formatted parts are keyed
   by the text, not by where it comes from: the static code block cache of a response is not used here, and a caller
   that streams untrusted text gives the streaming cache ($resultCellCache) a cache of its own (see formatStreaming in
   ACP/Rendering.wl). Callers outside the Formatting files reach this through `Wolfram`Chatbook`Common`` (see
   ACP/Rendering.wl and ACP/MCP.wl). *)
withUntrustedContent // beginDefinition;
withUntrustedContent // Attributes = { HoldFirst };

withUntrustedContent[ eval_ ] := Block[
    {
        image                    = untrustedImageLink,
        formatSpecialBoxes       = Identity,
        importHTMLEntities       = Identity,
        $useStaticCodeBlockCache = False
    },
    eval
];

withUntrustedContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Load Files*)
(* Rules.wl comes first, since Pipeline.wl and Tables.wl use its patterns while they load: *)
Get[ "Wolfram`Chatbook`Formatting`Rules`"            ];
Get[ "Wolfram`Chatbook`Formatting`Pipeline`"         ];
Get[ "Wolfram`Chatbook`Formatting`Blocks`"           ];
Get[ "Wolfram`Chatbook`Formatting`Tables`"           ];
Get[ "Wolfram`Chatbook`Formatting`Inline`"           ];
Get[ "Wolfram`Chatbook`Formatting`CodeBlocks`"       ];
Get[ "Wolfram`Chatbook`Formatting`CodeBlockButtons`" ];
Get[ "Wolfram`Chatbook`Formatting`ToolCalls`"        ];
Get[ "Wolfram`Chatbook`Formatting`WorkGroups`"       ];
Get[ "Wolfram`Chatbook`Formatting`WLBoxes`"          ];
Get[ "Wolfram`Chatbook`Formatting`Images`"           ];
Get[ "Wolfram`Chatbook`Formatting`MessageBoxes`"     ];
Get[ "Wolfram`Chatbook`Formatting`StreamSplit`"      ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    $languageIcons;
];

End[ ];
EndPackage[ ];
