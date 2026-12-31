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
(*thoughtsLabel*)
thoughtsLabel // beginDefinition;

(* Reasoning summaries store the time spent on each reasoning item: *)
thoughtsLabel[ KeyValuePattern @ { "Type" -> "Summary", "Duration" -> seconds_? NumberQ } ] :=
    thoughtsLabel @ Max[ 1, Round @ seconds ];

thoughtsLabel[ KeyValuePattern[ "Type" -> "Summary" ] ] :=
    tr @ "FormattingThinkingCompleteFallback";

(* Literal think tags are timed from when they're first displayed: *)
thoughtsLabel[ _Association ] := (
    If[ $thinkingEnd === None, $thinkingEnd = AbsoluteTime[ ] ];
    thoughtsLabel @ If[ NumberQ @ $thinkingStart && NumberQ @ $thinkingEnd,
                        Max[ 1, Round[ $thinkingEnd - $thinkingStart ] ],
                        None
                    ]
);

thoughtsLabel[ 1 ] :=
    tr[ "FormattingThinkingCompleteSingular" ];

thoughtsLabel[ seconds_Integer ] :=
    trTemplate[ "FormattingThinkingComplete", <| "time" -> ToString @ seconds |> ];

thoughtsLabel[ None ] :=
    tr @ "FormattingThinkingCompleteFallback";

thoughtsLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*formatThoughts*)
formatThoughts // beginDefinition;

formatThoughts[ thoughts_String ] :=
    formatThoughts[ thoughts, StringTrim @ thoughts ];

formatThoughts[ thoughts_, "" ] :=
    "";

formatThoughts[ thoughts_, trimmed_String ] :=
    Block[
        { $textDataFormatRules = $thoughtsFormatRules, $htmlEntitiesDecoded = True },
        TextData @ reformatTextData @ trimmed
    ];

formatThoughts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*thoughtsPreview*)

(* The first line of the thoughts as plain text, which is shown while the thoughts are collapsed. Reasoning summaries
   usually start with a bold heading (e.g. "**Planning the answer**"), so heading and bold markers are removed, and
   markdown escapes are replaced with the escaped characters, as in the formatted thoughts (see $$bold and
   $mdEscapedCharacters). Other inline formatting is left as it is.
   The preview is cut to a fixed number of characters, so that the row, and the progress indicator after it while
   streaming, fits in the sidebar and the assistant window at their default width of 360 pt (checked in a front end with
   prose and capitalized headings; text in capitals is wider). The row is opened to see more. *)
$thoughtsPreviewLength = 35;

thoughtsPreview // beginDefinition;

thoughtsPreview[ thoughts_String ] := With[
    {
        line = StringTrim @ StringReplace[
            First[ StringCases[ thoughts, Except[ WhitespaceCharacter ] ~~ Except[ "\n" ]..., 1 ], "" ],
            {
                StartOfString ~~ "#".. ~~ " ".. -> "",
                $$bold :> text,
                (* A bold heading that is still streaming: *)
                StartOfString ~~ "**" -> "",
                escaped: $$mdEscapedCharacter :> StringDrop[ escaped, 1 ]
            }
        ]
    },
    If[ StringLength @ line > $thoughtsPreviewLength,
        StringTrim @ StringTake[ line, $thoughtsPreviewLength ] <> "\[Ellipsis]",
        line
    ]
];

thoughtsPreview // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*streamingThoughtsPreview*)

(* While the thoughts are streaming, the preview is the most recent heading, so it shows what the model is working on
   (a reasoning summary that combines several reasoning items has a bold heading for each). A heading only counts once
   it's complete. Thoughts without headings show their first line: *)
$$thoughtsHeading = StartOfLine ~~ (("**" ~~ Except[ "*"|"\n" ].. ~~ "**") | ("#".. ~~ " " ~~ Except[ "\n" ]..)) ~~ " "... ~~ EndOfLine;

streamingThoughtsPreview // beginDefinition;
streamingThoughtsPreview[ thoughts_String ] := thoughtsPreview @ Last[ StringCases[ thoughts, $$thoughtsHeading ], thoughts ];
streamingThoughtsPreview // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*inlineSection*)
inlineSection // beginDefinition;

inlineSection[ content_, style_String ] :=
    inlineSection[ content, style, sectionMargins @ style, sectionFontSize @ style ];

inlineSection[ content_, style_String, margins: { { _, _ }, { _, _ } }, size_ ] := Cell[
    BoxData @ PaneBox[
        StyleBox[
            formatTextToBoxes @ content,
            style,
            CellFrame            -> 0,
            FontSize             -> size,
            ShowStringCharacters -> False
        ],
        ImageMargins -> margins
    ],
    "InlineSection",
    Background -> None
];

inlineSection // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*formatTextToBoxes*)
formatTextToBoxes // beginDefinition;
formatTextToBoxes[ text_String ] := formatTextToBoxes[ text, styleBox @ text ];
formatTextToBoxes[ text_String, formatted_String ] := ToBoxes @ unescapeMarkdownStrings @ formatted; (* before ToBoxes, which escapes backslashes *)
formatTextToBoxes[ text_String, data: $$textData ] := Cell[ TextData @ Flatten @ { data }, Background -> None ];
formatTextToBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*sectionMargins*)
sectionMargins // beginDefinition;
sectionMargins[ "Title"|"Section"|"Subsection"|"Subsubsection" ] := { { 0, 0 }, { 5, 15 } };
sectionMargins[ _String ] := { { 0, 0 }, { 2, 5 } };
sectionMargins // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*sectionFontSize*)
sectionFontSize // beginDefinition;
sectionFontSize[ "Title"   ] := 26;
sectionFontSize[ "Section" ] := 22;
sectionFontSize[ _String   ] := Inherited;
sectionFontSize // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeBulletCell*)
makeBulletCell // beginDefinition;

makeBulletCell[ "", item_String ] := {
    "\n",
    Cell[
        TextData @ Flatten @ {
            StyleBox[ "\[Bullet]", FontColor -> color @ "Gray50_75" ],
            " ",
            formatTextString @ item
        },
        "InlineItem"
    ]
};

makeBulletCell[ whitespace_String, item_String ] := {
    "\n",
    Cell[
        TextData @ Flatten @ {
            whitespace,
            StyleBox[ "\[Bullet]", FontColor -> color @ "Gray50_75" ],
            " ",
            formatTextString @ item
        },
        "InlineSubitem"
    ]
};

makeBulletCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeBlockQuoteCell*)
makeBlockQuoteCell // beginDefinition;

makeBlockQuoteCell[ quote_String ] := Cell[
    BoxData @ GridBox[
        {
            {
                PaneBox[
                    formatTextToBoxes @ StringDelete[ StringTrim @ quote, StartOfLine ~~ ">" ~~ " "... ],
                    ImageMargins -> 5,
                    ImageSize    -> { Full, Automatic },
                    BaseStyle    -> { "Text", FontColor -> color @ "Gray35_86" }
                ]
            }
        },
        AutoDelete        -> False,
        GridBoxBackground -> { "Columns" -> { { color @ "Gray100_28" } } },
        GridBoxDividers   -> {
            "ColumnsIndexed" -> { 1 -> Directive[ LightDarkSwitched[ RGBColor[ "#DEF0FF" ], RGBColor[ "#40546C" ] ], AbsoluteThickness[ 4 ] ] },
            "Rows"           -> { { False } }
        },
        GridBoxItemSize -> { "Columns" -> { { Automatic } }, "Rows" -> { { Automatic } } }
    ],
    "BlockQuote",
    Background -> None
];

makeBlockQuoteCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeDiscardedMaterialCell*)
makeDiscardedMaterialCell // beginDefinition;

makeDiscardedMaterialCell[ stuff___ ] :=
    makeDiscardedMaterialCell0 @ joinAdjacentStrings @ Flatten[ makeResultCell /@ { stuff } ];

makeDiscardedMaterialCell // endDefinition;


makeDiscardedMaterialCell0 // beginDefinition;

makeDiscardedMaterialCell0[ _List ] /; $dynamicText := {
    Cell[
        BoxData @ ToBoxes @ fakeOpenerView @ tr @ "FormattingDiscardedMaterial",
        "DiscardedMaterial",
        Background -> None
    ],
    "\n"
};

makeDiscardedMaterialCell0[ textData_List ] := {
    Cell[
        BoxData @ ToBoxes @ openerView[
            { tr @ "FormattingDiscardedMaterial", compressUntilViewed @ discardedMaterialColumn @ textData, "Discarded" },
            False
        ],
        "DiscardedMaterial",
        Background -> None
    ],
    "\n"
};

makeDiscardedMaterialCell0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*discardedMaterialColumn*)
$$discardedToolCallCell = Cell[ _, "InlineToolCall" | "FailedToolCall", ___ ];

discardedMaterialColumn // beginDefinition;

discardedMaterialColumn[ textData_List ] := Column[
    discardedMaterialRow /@ discardedMaterialGroups @ textData,
    Spacings -> 0.5
];

discardedMaterialColumn // endDefinition;


discardedMaterialRow // beginDefinition;

discardedMaterialRow[ group_List ] := RawBoxes @ Cell[
    TextData @ group,
    "Text",
    Background  -> None,
    FontOpacity -> 0.5
];

discardedMaterialRow // endDefinition;


discardedMaterialGroups // beginDefinition;

discardedMaterialGroups[ textData_List ] := Split[ textData, ! MatchQ[ #2, $$discardedToolCallCell ] & ];

discardedMaterialGroups // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
