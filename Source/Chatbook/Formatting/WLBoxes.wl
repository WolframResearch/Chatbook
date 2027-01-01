(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`Common`"    ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*wlStringToBoxes*)
wlStringToBoxes // beginDefinition;

(* While streaming, folded code is hidden behind an icon, up to the end if the tag isn't closed yet. This is only an
   approximation (e.g. for tags in strings or in other tags), since it runs for every chunk: *)
wlStringToBoxes[ string_String ] /; $dynamicText :=
    formatSpecialBoxes @ StringReplace[
        string,
        RegularExpression[ "(?is)<Iconize\\b.*?(?:</Iconize>|\\z)" ] :> $foldedCodePlaceholder
    ];

wlStringToBoxes[ string_String ] :=
    string // RightComposition[
        (* Embedded boxes stay part of the code. This is needed for the boxes too, since the front end turns escapes of
           characters (e.g. \:f7c1) into the characters: *)
        escapeLinearSyntax,
        preprocessSandboxString,
        If[ TrueQ @ $autoCorrectWLCode, autoCorrectWLCodeBlock, Identity ],
        stringToBoxes,
        escapeLinearSyntax,
        inlineExpressionURIs,
        formatSpecialBoxes
    ];

wlStringToBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*autoCorrectWLCodeBlock*)
autoCorrectWLCodeBlock // beginDefinition;

autoCorrectWLCodeBlock[ code_String ] := Lookup[
    $correctedCodeCache,
    code,
    Enclose[
        Module[ { checked, corrected },
            checked = ConfirmBy[
                LogChatTiming @ CodeCheckFix[ code, "Target" -> "Assistant" ],
                AssociationQ,
                "CodeCheckFix"
            ];
            corrected = ConfirmBy[ autoCorrectWLCodeBlock @ checked, StringQ, "Result" ];
            addToCache[ $correctedCodeCache, $maxCorrectedCodeCacheSize, code, corrected ]
        ],
        throwInternalFailure
    ]
];

autoCorrectWLCodeBlock[ KeyValuePattern @ { "OriginalCode" -> code_String, "FixedCode" -> _Missing } ] := code;
autoCorrectWLCodeBlock[ KeyValuePattern[ "FixedCode" -> fixed_String ] ] := fixed;

autoCorrectWLCodeBlock // endDefinition;

$correctedCodeCache        = <| |>;
$maxCorrectedCodeCacheSize = 500;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatSpecialBoxes*)
formatSpecialBoxes // beginDefinition;

formatSpecialBoxes[ string_String ] :=
    StringReplace[
        string,
        {
            "\[FreeformPrompt][\"" ~~ q: Except[ "]"|"\\" ].. ~~ ("]"|EndOfString) :>
                ToString[ RawBoxes @ formatNLInputFast @ q, StandardForm ],
            "ResourceFunction[\"" ~~ name: $$resourceName ~~ ("\"]"|EndOfString) :>
                ToString[ RawBoxes @ formatResourceFunctionFast @ name, StandardForm ],
            "PacletSymbol[" ~~ $$ws ~~ "\"" ~~ paclet: Except[ "\""|"\\" ].. ~~ "\"" ~~ $$ws ~~ "," ~~ $$ws ~~
                "\"" ~~ symbol: Except[ "\""|"\\" ].. ~~ "\"" ~~ $$ws ~~ ("]"|EndOfString) :>
                    ToString[ RawBoxes @ formatPacletSymbol[ paclet, symbol ], StandardForm ],
            "Placeholder[\"" ~~ p: (("\\\""|Except[ "\""|"\\" ])..) ~~ ("\"]"|EndOfString) :>
                ToString[ RawBoxes @ formatPlaceholderFast @ p, StandardForm ]
        }
    ];

formatSpecialBoxes[ boxes_ ] :=
    boxes /. {
        RowBox @ { "\[FreeformPrompt]", "[", q_String? quotedStringQ, "]" } :>
            RuleCondition @ If[ TrueQ[ $dynamicText || $useFastNLInputFormatting ],
                                formatNLInputFast @ q,
                                formatNLInputSlow @ q
                            ]
        ,
        RowBox @ { "\[FreeformPrompt]", "[", RowBox @ { q_String? quotedStringQ, ",", _ }, "]" } :>
            RuleCondition @ If[ TrueQ[ $dynamicText || $useFastNLInputFormatting ],
                                formatNLInputFast @ q,
                                formatNLInputSlow @ q
                            ]
        ,
        RowBox @ { "\[FreeformPrompt]", "[", q_String } /; StringMatchQ[ q, "\""~~Except[ "\""|"\\" ]..~~("\""|"") ] :>
            RuleCondition @ formatNLInputFast @ q
        ,
        RowBox @ { "ResourceFunction", "[", name_String, "]" } /; StringMatchQ[ name, "\"" ~~ $$resourceName ~~ "\"" ] :>
            RuleCondition @ If[ TrueQ @ $dynamicText,
                                formatResourceFunctionFast @ name,
                                formatResourceFunctionSlow @ name
                            ]
        ,
        box: RowBox @ { "PacletSymbol", "[", ___, "]" } /; literalBoxesQ @ box :>
            RuleCondition @ formatPacletSymbol @ box
        ,
        box: RowBox @ { "DateObject", "[", ___, "]" } /; literalBoxesQ @ box :>
            RuleCondition @ formatDateObjectBoxes @ box
        ,
        box: RowBox @ { $$colorConstructor, "[", ___, "]" } /; literalBoxesQ @ box :>
            With[ { swatch = Quiet @ ToExpression[ box, StandardForm, MakeBoxes ] },
                swatch /; MatchQ[ swatch, _TemplateBox ]
            ]
        ,
        RowBox @ { "Placeholder", "[", label: Except[ RowBox @ { ___, ",", ___ } ], "]" } /; ! linearSyntaxQ @ label :>
            RuleCondition @ formatPlaceholderBoxes @ label
        ,
        (* The arguments are formatted first, so that the folded code is what a notebook would evaluate: *)
        RowBox @ { head: "Wolfram`Chatbook`Common`foldedCode" | "IconizedObject", "[", args__, "]" } :>
            RuleCondition @ formatFoldedCode @ RowBox @ { head, "[", Sequence @@ formatSpecialBoxes @ { args }, "]" }
        ,
        box: RowBox @ { h: "Entity"|"EntityClass"|"EntityProperty", "[", a_, "]" } /; literalBoxesQ @ box :>
            With[ { b = formatEntityBoxes @ RowBox @ { h, "[", formatSpecialBoxes @ a, "]" } },
                  b /; b =!= box
            ]
    };

formatSpecialBoxes // endDefinition;

(* Color constructors that render as interactive color pickers in notebooks: *)
$$colorConstructor = Alternatives[
    "CMYKColor",
    "GrayLevel",
    "Hue",
    "LABColor",
    "LCHColor",
    "LightDarkSwitched",
    "LUVColor",
    "RGBColor",
    "ThemeColor",
    "XYZColor"
];

(* The names of published resource functions. Anything else (e.g. a URL) stays code: *)
$$resourceName = (LetterCharacter|DigitCharacter|"$")..;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*literalBoxesQ*)

(* Dates, entities, colors and paclet symbols are only typeset when their arguments are written out: numbers, strings
   without escapes, lists, rules and other such expressions, but no other symbols. Typesetting them evaluates the
   arguments, and code that the model wrote must not be evaluated just because it's displayed: *)
literalBoxesQ // beginDefinition;
literalBoxesQ[ RowBox[ boxes_List ] ] := AllTrue[ boxes, literalBoxesQ ];
literalBoxesQ[ box_String ] := quotedStringQ @ box || StringMatchQ[ box, $$literalToken ];
literalBoxesQ[ _ ] := False;
literalBoxesQ // endDefinition;

$$literalToken = Alternatives[
    (DigitCharacter|"."|"`"|"*^"|"*^-")..,
    WhitespaceCharacter..,
    "\[IndentingNewLine]"|"["|"]"|"{"|"}"|","|"->"|"\[Rule]"|"+"|"-"|Verbatim[ "*" ]|"/"|"\"\"",
    "All"|"Automatic"|"CalendarType"|"DateObject"|"Entity"|"EntityClass"|"EntityProperty"|"None"|"PacletSymbol"|"TimeZone",
    $$colorConstructor
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*quotedStringQ*)
quotedStringQ // beginDefinition;
quotedStringQ[ q_String ] := StringMatchQ[ q, "\""~~Except[ "\""|"\\" ]..~~"\"" ];
quotedStringQ[ ___ ] := False;
quotedStringQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*linearSyntaxQ*)

(* Whether code has embedded boxes (see escapeLinearSyntax), which the front end shows where strings don't have quotes: *)
linearSyntaxQ // beginDefinition;
linearSyntaxQ[ boxes_ ] := ! FreeQ[ boxes, _String? (StringContainsQ[ "\\!"|"\\*" ]) ];
linearSyntaxQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatPacletSymbol*)
formatPacletSymbol // beginDefinition;

formatPacletSymbol[ box_RowBox ] :=
    With[ { held = Quiet @ ToExpression[ box, StandardForm, HoldComplete ] },
        If[ MatchQ[ held, HoldComplete @ PacletSymbol[ _String, _String ] ],
            formatPacletSymbol @ held,
            box
        ]
    ];

formatPacletSymbol[ HoldComplete @ PacletSymbol[ paclet_String, symbol_String ] ] :=
    formatPacletSymbol[ paclet, symbol ];

formatPacletSymbol[ paclet_String, symbol_String ] :=
    If[ StringContainsQ[ paclet, "/" ],
        (* Only use paclet repository formatting for publisher/name style paclets: *)
        $pacletRepositoryPacletSymbolBoxes[ paclet, symbol ],
        MakeBoxes @ PacletSymbol[ paclet, symbol ]
    ];

formatPacletSymbol // endDefinition;

(* TODO: This has a temporary fallback mechanism until PacletResource is updated. *)
$pacletRepositoryPacletSymbolBoxes := $pacletRepositoryPacletSymbolBoxes = (
    needsPackage[ "PacletResource`" ];
    If[ ToExpression[ "PacletResource`PacletRepositoryPacletSymbolBoxes", InputForm, DownValues ] === { },
        With[ { s = Symbol[ "PacletResource`Private`fancyPacletSymbolBoxes" ] },
            s[ HoldComplete[ #1 ], #1, #2 ] &
        ],
        Symbol[ "PacletResource`PacletRepositoryPacletSymbolBoxes" ]
    ]
);

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatEntityBoxes*)
formatEntityBoxes // beginDefinition;

formatEntityBoxes[ boxes_RowBox ] := Lookup[
    $entityBoxesCache,
    boxes,
    Quiet @ Module[ { new },
        new = Quiet @ ToExpression[ boxes, StandardForm, MakeBoxes ];
        addToCache[
            $entityBoxesCache,
            $maxEntityBoxesCacheSize,
            boxes,
            If[ MatchQ[ new, _TemplateBox ], new, boxes ]
        ]
    ]
];

formatEntityBoxes // endDefinition;

$entityBoxesCache        = <| |>;
$maxEntityBoxesCacheSize = 500;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatDateObjectBoxes*)
formatDateObjectBoxes // beginDefinition;

formatDateObjectBoxes[ boxes_RowBox ] :=
    Quiet @ Module[ { held, date },
        held = ToExpression[ boxes, StandardForm, HoldComplete ];
        If[ MatchQ[ held, _[ $$possibleDateObject ] ],
            date = Quiet @ ReleaseHold @ held;
            If[ DateObjectQ @ date,
                ToBoxes @ date,
                boxes
            ],
            boxes
        ]
    ];

formatDateObjectBoxes // endDefinition;


$$possibleDateObject = HoldPattern @ DateObject[
    { (_Real|_Integer).. },
    ___String,
    (_Real|_Integer)...,
    OptionsPattern[ ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatPlaceholderBoxes*)

(* Wraps the already-parsed label boxes directly instead of going through MakeBoxes, since parsing the label with
   ToExpression could create symbols and typeset them with unwanted context qualifications: *)
formatPlaceholderBoxes // beginDefinition;
formatPlaceholderBoxes[ label_ ] := TagBox[ FrameBox @ label, "Placeholder" ];
formatPlaceholderBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatPlaceholderFast*)
formatPlaceholderFast // beginDefinition;
formatPlaceholderFast[ p_String ] := formatPlaceholderBoxes[ "\"" <> p <> "\"" ];
formatPlaceholderFast // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatFoldedCode*)

(* Displays code that the AI folded with an <Iconize> tag (see foldedCodeString) the way notebooks display iconized
   selections: *)
formatFoldedCode // beginDefinition;

(* Code with embedded boxes (linear syntax) is left as it is (foldedCodeString does this for tags): *)
formatFoldedCode[ box: RowBox @ { "IconizedObject", __ } ] /; linearSyntaxQ @ box := box;

formatFoldedCode[ box_RowBox ] := Replace[
    Quiet @ ToExpression[ box, StandardForm, HoldComplete ],
    {
        HoldComplete[ folded: foldedCode[ Automatic|_String, ___ ] ] :> foldedCodeBoxes @ folded,
        (* Saved chats can have code that was folded with IconizedObject instead of a tag, where a string as the last
           argument is the label: *)
        HoldComplete @ IconizedObject[ code__, label_String: Automatic ] :> foldedCodeBoxes @ foldedCode[ label, code ],
        (* Something in the code has boxes that can't be read (e.g. the summary box of a large object): *)
        _ :> Replace[ box, RowBox @ { Except[ "IconizedObject" ], "[", RowBox @ { _, ",", code__ }, "]" } :> RowBox @ { code } ]
    }
];

formatFoldedCode // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*foldedCodeBoxes*)
foldedCodeBoxes // beginDefinition;
foldedCodeBoxes // Attributes = { HoldAllComplete };

(* The icon shows the head of the code, which has to be a symbol for that. IconizedObject also doesn't hold code that has
   one of the three heads here. Such code has the icon of a Sequence, like several arguments: *)
foldedCodeBoxes[ foldedCode[ label_, code: Except[ (Evaluate|Release|String|_[ ___ ])[ ___ ] ] ] ] :=
    MakeBoxes @ IconizedObject[ code, label ];

foldedCodeBoxes[ foldedCode[ label_, code___ ] ] := Replace[
    MakeBoxes @ IconizedObject[ Sequence @ code, label ],
    Verbatim[ Sequence ][ arg_ ] :> arg,
    { 1 }
];

foldedCodeBoxes // endDefinition;

(* An iconized object with nothing in it, as a string of boxes that can be used in code that's still streaming: *)
$foldedCodePlaceholder := $foldedCodePlaceholder =
    ToString[ RawBoxes @ MakeBoxes @ IconizedObject[ Sequence[ ], Automatic ], StandardForm ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatResourceFunctionFast*)
formatResourceFunctionFast // beginDefinition;

formatResourceFunctionFast[ name_String ] := (
    needsPackage[ "FunctionResource`" ];
    FunctionResource`InertResourceFunctionBoxes[ "Published", StringTrim[ name, "\"" ] ]
);

formatResourceFunctionFast // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatResourceFunctionSlow*)
formatResourceFunctionSlow // beginDefinition;

formatResourceFunctionSlow[ name_String ] := (
    needsPackage[ "FunctionResource`" ];
    FunctionResource`MakeResourceFunctionBoxes @ StringTrim[ name, "\"" ]
);

formatResourceFunctionSlow // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatNLInputFast*)
formatNLInputFast // beginDefinition;

formatNLInputFast[ q_String ] := OverlayBox[
    {
        FrameBox[
            StyleBox[ q, ShowStringCharacters -> False, FontWeight -> Plain ],
            BaseStyle      -> { "CalculateInput", LineBreakWithin -> False },
            FrameStyle     -> color @ "Gray85_41",
            RoundingRadius -> 3,
            ImageMargins   -> { { 5, 0 }, { 0, 0 } },
            FrameMargins   -> { { 6, 3 }, { 3, 3 } },
            StripOnInput   -> False
        ],
        Append[ $freeformPromptBox, Background -> color @ "Gray100_28" ]
    },
    Alignment -> { Left, Baseline }
];

formatNLInputFast // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatNLInputSlow*)
formatNLInputSlow // beginDefinition;

formatNLInputSlow[ query_String ] :=
    With[
        {
            h = If[ StringMatchQ[ query, "\""~~__~~"\"" ],
                    ToExpression[ query, InputForm, HoldComplete ],
                    query
                ]
        },
        Lookup[
            $freeformBoxesCache,
            query,
            addToCache[
                $freeformBoxesCache,
                $maxFreeformBoxesCacheSize,
                query,
                ReplaceAll[
                    ToBoxes @ WolframAlpha[ ReleaseHold @ h, "LinguisticAssistant" ],
                    as: KeyValuePattern[ "open" -> { 1, 2 } ] :> RuleCondition @ <| as, "open" -> { 1 } |>
                ]
            ]
        ] /; MatchQ[ h, HoldComplete[ _String ] ]
    ];

formatNLInputSlow // endDefinition;

$freeformBoxesCache        = <| |>;
$maxFreeformBoxesCacheSize = 100;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*stringToBoxes*)
stringToBoxes // beginDefinition;

stringToBoxes[ s_String ] /; $dynamicText := StringReplace[
    s,
    "InlinedExpression[\"" ~~ LetterCharacter.. ~~ "://" ~~ (LetterCharacter|DigitCharacter|"-").. ~~ "\"]" :>
        $expressionURIPlaceholder
];

stringToBoxes[ s_String /; StringMatchQ[ s, "\"" ~~ __ ~~ "\"" ] ] :=
    With[ { str = stringToBoxes @ StringTrim[ s, "\"" ] }, "\""<>str<>"\"" /; StringQ @ str ];

stringToBoxes[ s_String ] :=
    adjustBoxSpacing @ stringToBoxes0 @ reparseBoxStructurePacket @ s;

stringToBoxes // endDefinition;


stringToBoxes0 // beginDefinition;
stringToBoxes0[ boxes_? boxDataQ ] := boxes;
stringToBoxes0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reparseBoxStructurePacket*)
reparseBoxStructurePacket // beginDefinition;

reparseBoxStructurePacket[ string_String ] := Replace[
    usingFrontEnd @ MathLink`CallFrontEnd @ FrontEnd`ReparseBoxStructurePacket @ StyleBox[
        string,
        ShowStringCharacters -> True
    ],
    StyleBox[ boxes_, ___ ] :> boxes
];

reparseBoxStructurePacket // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*boxDataQ*)
boxDataQ // beginDefinition;
boxDataQ[ _String? StringQ ] := True;
boxDataQ[ boxes_List ] := AllTrue[ boxes, boxDataQ ];
boxDataQ[ (_? boxSymbolQ)[ ___ ] ] := True;
boxDataQ[ _ ] := False;
boxDataQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*boxSymbolQ*)
(* System` symbols whose names end in "Box" that are not boxes *)
$$notBoxSymbol = HoldPattern @ Alternatives[
    CoordinateBoundingBox,
    EvaluationBox,
    GeoBoundingBox,
    ParentBox,
    UnitBox
];

boxSymbolQ // beginDefinition;
boxSymbolQ[ $$notBoxSymbol ] := False;
boxSymbolQ[ RowBox ] := True;
boxSymbolQ[ s_Symbol ] := boxSymbolQ[ s ] = Context @ s === "System`" && StringEndsQ[ SymbolName @ s, "Box" ];
(* A head that is not a symbol (f[x] in f[x][y]): *)
boxSymbolQ[ _ ] := False;
boxSymbolQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*adjustBoxSpacing*)
adjustBoxSpacing // beginDefinition;
adjustBoxSpacing[ row: RowBox @ { "(*", ___, "*)" } ] := row;
adjustBoxSpacing[ "\n" ] := "\[IndentingNewLine]";
adjustBoxSpacing[ s_String ] /; $CloudEvaluation := Lookup[ $autoOperatorRenderings, s, s ];
adjustBoxSpacing[ RowBox[ items_List ] ] := RowBox[ adjustBoxSpacing /@ adjustSequenceSpacing @ items ];
adjustBoxSpacing[ box_ ] := box;
adjustBoxSpacing // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*adjustSequenceSpacing*)
adjustSequenceSpacing // beginDefinition;

adjustSequenceSpacing[ items_List ] := SequenceReplace[
    items,
    {
        { $space, op: $infixOperators, $space  } :> op,
        { $space, op: $infixOperators } :> op,
        { op: $infixOperators, $space } :> op,
        { ",", $space } -> ","
    }
];

adjustSequenceSpacing // endDefinition;

$space = " "|"  "|"   ";
$infixOperators = "+"|"-"|"*"|"/"|"^"|"&&"|"||"|"=="|"==="|"!="|"=!="|"<"|"<="|">"|">="|"->"|":>"|"="|":=";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
