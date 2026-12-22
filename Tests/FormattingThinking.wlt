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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Characterization tests for think tags (literal <think>/<thinking> tags and reasoning summaries written as
   <think type='summary' id='...'>), the formatting of their contents, their labels and metadata, their serialization,
   and <speech-input> elements. They describe what the formatter currently does, so that a rewrite can be checked
   against them. Tests/Reasoning.wlt covers the reasoning stream conversion and chat messages; this file focuses on
   the formatter side.

   A think tag becomes an inline cell holding a template box:
   - closed tags give a "ThoughtsOpener" template box with four arguments
         { formatted thoughts, label boxes, metadata association, preview boxes }
     (collapsed, showing the preview, which is the first line of the thoughts as plain text, see thoughtsPreview in
     Formatting/Blocks.wl; the label, e.g. "Thought for N seconds", is shown when it's open),
   - closed tags with only whitespace inside give an "EmptyThoughts" template box with three arguments
         { "", label boxes, metadata association }
     (label only),
   - unterminated tags while streaming give a "StreamingThoughts" template box with one argument, { preview boxes }. The
     thoughts aren't formatted until they're finished, and the preview is the "Thinking" label until there is some
     text, then the most recent heading (or the first line if there are no headings), and
   - unterminated tags in a finished response (e.g. a chat that was stopped) are shown like closed tags.
   The metadata is <| "Type" -> "Literal" |> for literal tags and <| "Type" -> "Summary", "ID" -> ..., ... |> for
   reasoning summaries. CellToString reads it to write the tag back (see reasoningBoxToString in Reasoning.wl). The
   streaming "StreamingThoughts" box has no thoughts, so it's written as "".

   Labels of literal tags depend on the global timers $thinkingStart and $thinkingEnd (reset for each chat by
   withChatState), and streaming output is cached in $resultCellCache (reset for each response by SendChat.wl), so
   every test runs in thinkingState, which gives each test a fresh copy of that state. *)

thinkingState // Attributes = { HoldFirst };
thinkingState[ eval_ ] := thinkingState[ eval, None, None, <| |> ];
thinkingState[ eval_, start_, end_ ] := thinkingState[ eval, start, end, <| |> ];
thinkingState[ eval_, start_, end_, data_Association ] := Block[
    {
        Wolfram`Chatbook`Common`$thinkingStart   = start,
        Wolfram`Chatbook`Common`$thinkingEnd     = end,
        Wolfram`Chatbook`Common`$resultCellCache = <| |>,
        Wolfram`Chatbook`Common`$reasoningData   = data
    },
    eval
];

(* Normalized TextData items (see NormalizeTextData in Tests/Common.wl): *)
thinkingFormat[ md_String ] := thinkingFormat[ md, "Finished" ];
thinkingFormat[ md_String, status_String ] := thinkingState @ NormalizeTextData @ FormatMarkdown[ md, status ];

(* Every think box in formatted items, as
       { "ThoughtsOpener", normalized thoughts, label, metadata, preview },
       { "EmptyThoughts", "", label, metadata } or
       { "StreamingThoughts", preview }.
   A box with other arguments is left as thinkingBoxInfo[ box ], so that it doesn't match: *)
$$thinkingTemplate = "ThoughtsOpener" | "StreamingThoughts" | "ThinkingOpener" | "EmptyThoughts";

thinkingBoxesIn[ items_ ] :=
    Cases[ items, box: TemplateBox[ _, $$thinkingTemplate, ___ ] :> thinkingBoxInfo @ box, Infinity ];

thinkingBoxInfo[ TemplateBox[ { thoughts_, label_, meta_, preview_ }, name: "ThoughtsOpener", ___ ] ] :=
    { name, NormalizeTextData @ thoughts, label, meta, preview };

thinkingBoxInfo[ TemplateBox[ { thoughts_, label_, meta_ }, name: "EmptyThoughts", ___ ] ] :=
    { name, thoughts, label, meta };

thinkingBoxInfo[ TemplateBox[ { preview_ }, name: "StreamingThoughts", ___ ] ] :=
    { name, preview };

thinkingBoxes[ md_String ] := thinkingBoxes[ md, "Finished" ];
thinkingBoxes[ md_String, status_String ] := thinkingState @ thinkingBoxesIn @ FormatMarkdown[ md, status ];

(* The normalized thoughts of the first box that has some (a streaming "StreamingThoughts" box doesn't): *)
thinkingThoughts[ md_String ] := thinkingThoughts[ md, "Finished" ];
thinkingThoughts[ md_String, status_String ] :=
    FirstCase[ thinkingBoxes[ md, status ], { "ThoughtsOpener"|"EmptyThoughts", thoughts_, ___ } :> thoughts, $Failed ];

(* The preview boxes of a preview text (a string in quotes): *)
thinkingPreview[ text_String ] := ToBoxes @ text;

(* Round trip through CellToString, ignoring the invisible spaces that come before some line breaks: *)
thinkingRoundTrip[ md_String ] := thinkingRoundTrip[ md, "Finished" ];
thinkingRoundTrip[ md_String, status_String ] :=
    thinkingState @ StringReplace[ MarkdownRoundTrip[ md, status ], " ".. ~~ "\n" -> "\n" ];

(* Patterns for the inline cells that hold the think boxes. The streaming thinking cell only holds the preview, and has
   no line break after it, since it always extends to the end of the text: *)
thinkingThoughtsCell[ thoughts_, label_, meta_, preview_ ] :=
    Cell[ BoxData @ TemplateBox[ { thoughts, label, meta, preview }, "ThoughtsOpener", ___ ], "ThoughtsOpener", ___ ];

thinkingOpenerCell[ preview_ ] :=
    Cell[ BoxData @ TemplateBox[ { preview }, "StreamingThoughts", ___ ], "StreamingThoughts", ___ ];

(* Empty thoughts use the "ThoughtsOpener" cell style with the "EmptyThoughts" template box: *)
thinkingEmptyCell[ label_, meta_ ] :=
    Cell[ BoxData @ TemplateBox[ { "", label, meta }, "EmptyThoughts", ___ ], "ThoughtsOpener", ___ ];

(* Plain thoughts, which could be stored as TextData (split into any number of strings) or as a string with no visible
   difference: *)
thinkingText[ s_String ] := _? (MatchQ[ NormalizeTextData @ #, TextData @ { s } | s ] &);

(* Labels. Fixed labels are front end resources, so they are localized by the front end; labels with a number of
   seconds fill in the "FormattingThinkingComplete" template in the front end's "System" kernel. The "Thinking" label
   is the preview of streaming thoughts that have no text yet: *)
thinkingResourceLabel[ name_String ] :=
    DynamicBox[ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", name ], ___ ], ___ ];

$thinkingActiveLabel    = thinkingResourceLabel[ "FormattingThinkingActive"           ]; (* "Thinking"             *)
$thinkingFallbackLabel  = thinkingResourceLabel[ "FormattingThinkingCompleteFallback" ]; (* "Thought"              *)
$thinkingOneSecondLabel = thinkingResourceLabel[ "FormattingThinkingCompleteSingular" ]; (* "Thought for a second" *)

thinkingSecondsLabel[ n_Integer ] := With[ { time = ToString @ n },
    DynamicBox[
        ToBoxes[ _Function[ "FormattingThinkingComplete", { "time" -> time }, HoldPattern @ FrontEndResource[ __ ] ], ___ ],
        ___,
        Evaluator -> "System",
        ___
    ]
];

$thinkingLiteralMeta = <| "Type" -> "Literal" |>;

(* Metadata with exactly these keys and values, in any order: *)
thinkingMeta[ rules___Rule ] := With[ { r = Sort @ { rules } }, _Association? (Sort @ Normal @ # === r &) ];

$$thinkingBullet = StyleBox[ "\[Bullet]", FontColor -> _ ];

(* The tool short names of the default tools, as in a chat, so that simple tool calls like "/wl" are recognized: *)
$thinkingHandlerData := <|
    "ToolShortNames" -> Association @ KeyValueMap[
        Wolfram`Chatbook`Common`toolShortName[ #2 ] -> #2 &,
        Wolfram`Chatbook`$DefaultTools
    ]
|>;

(* formatSpeechInput currently fails for every input (see the Speech Input section), so the speech tests replace it
   with this stub to check which text the parsing rules pass to it: *)
thinkingSpeechStub // ClearAll;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Think Tags*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Closed Tags*)

(* A closed <think> tag becomes a collapsed "ThoughtsOpener" box. Its trailing line break is trimmed at the end of
   the text. Without timers, literal tags get the fallback label: *)
VerificationTest[
    thinkingFormat[ "<think>Some thoughts</think>" ],
    {
        thinkingThoughtsCell[
            thinkingText[ "Some thoughts" ],
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            thinkingPreview[ "Some thoughts" ]
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Literal-Closed"
]

(* <thinking> tags are treated the same as <think> tags: *)
VerificationTest[
    thinkingFormat[ "<thinking>Some thoughts</thinking>" ],
    {
        thinkingThoughtsCell[
            thinkingText[ "Some thoughts" ],
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            thinkingPreview[ "Some thoughts" ]
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thinking-Tag-Closed"
]

(* Tags are matched case-insensitively: *)
VerificationTest[
    thinkingBoxes /@ { "<THINK>A</THINK>", "<Thinking>B</THINKING>", "<think>C</THINK>" },
    {
        { { "ThoughtsOpener", TextData @ { "A" }, $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "A" ] } },
        { { "ThoughtsOpener", TextData @ { "B" }, $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "B" ] } },
        { { "ThoughtsOpener", TextData @ { "C" }, $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "C" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Tags-Ignore-Case"
]

(* The box is followed by a line break, so the text after it starts on a new line after a blank line: *)
VerificationTest[
    thinkingFormat[ "Before\n<think>\nSome thoughts\n</think>\nAfter" ],
    {
        "Before\n",
        thinkingThoughtsCell[
            thinkingText[ "Some thoughts" ],
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            thinkingPreview[ "Some thoughts" ]
        ],
        "\n\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Text-Before-And-After"
]

(* Blank lines around the tags give the same result: *)
VerificationTest[
    thinkingFormat[ "Before\n\n<think>\nSome thoughts\n</think>\n\nAfter" ],
    thinkingFormat[ "Before\n<think>\nSome thoughts\n</think>\nAfter" ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-Blank-Lines-Around"
]

(* Text directly after the closing tag still starts on a new line: *)
VerificationTest[
    thinkingFormat[ "<think>x</think>Answer" ],
    { thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ], "\nAnswer" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Text-Directly-After"
]

(* Extra blank lines after the closing tag are kept: *)
VerificationTest[
    thinkingFormat[ "<think>x</think>\n\n\nAnswer" ],
    { thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ], "\n\n\nAnswer" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Extra-Blank-Lines-After"
]

(* Text directly before the opening tag stays on the same line: *)
VerificationTest[
    thinkingFormat[ "Answer:<think>x</think>" ],
    { "Answer:", thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Text-Directly-Before"
]

(* A think tag in the middle of a paragraph is recognized, and the rest of the paragraph starts on a new line: *)
VerificationTest[
    thinkingFormat[ "Hello <think>x</think> world" ],
    {
        "Hello ",
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        s_String /; StringStartsQ[ s, "\n" ] && StringTrim @ s === "world"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Mid-Paragraph"
]

(* Whitespace around the only think tag is trimmed: *)
VerificationTest[
    thinkingFormat[ "   <think>x</think>   " ],
    { thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Surrounding-Whitespace"
]

(* Several think blocks are formatted separately: *)
VerificationTest[
    thinkingFormat[ "<think>A</think>\nMiddle\n<think>B</think>\nEnd" ],
    {
        thinkingThoughtsCell[ thinkingText[ "A" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "A" ] ],
        "\n\nMiddle\n",
        thinkingThoughtsCell[ thinkingText[ "B" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "B" ] ],
        "\n\nEnd"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Multiple-Blocks"
]

(* Adjacent think blocks are separated by a single line break: *)
VerificationTest[
    thinkingFormat[ "<think type='summary' id='a'>A</think><think type='summary' id='b'>B</think>Done" ],
    {
        thinkingThoughtsCell[
            thinkingText[ "A" ],
            $thinkingFallbackLabel,
            thinkingMeta[ "Type" -> "Summary", "ID" -> "a" ],
            thinkingPreview[ "A" ]
        ],
        "\n",
        thinkingThoughtsCell[
            thinkingText[ "B" ],
            $thinkingFallbackLabel,
            thinkingMeta[ "Type" -> "Summary", "ID" -> "b" ],
            thinkingPreview[ "B" ]
        ],
        "\nDone"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Adjacent-Blocks"
]

(* Consecutive summaries as Chatbook writes them (each closed with "\n</think>\n", see Reasoning.wl) are separated by
   a single line break, as are other blocks (see spaceWorkBlocks, GH#2045). The text after the last one starts after a
   blank line: *)
VerificationTest[
    thinkingFormat[ "<think type='summary' id='a'>\nA\n</think>\n<think type='summary' id='b'>\nB\n</think>\nDone" ],
    {
        thinkingThoughtsCell[
            thinkingText[ "A" ],
            $thinkingFallbackLabel,
            thinkingMeta[ "Type" -> "Summary", "ID" -> "a" ],
            thinkingPreview[ "A" ]
        ],
        "\n",
        thinkingThoughtsCell[
            thinkingText[ "B" ],
            $thinkingFallbackLabel,
            thinkingMeta[ "Type" -> "Summary", "ID" -> "b" ],
            thinkingPreview[ "B" ]
        ],
        "\n\nDone"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Consecutive-Summaries"
]

(* Think tags don't nest: the first closing tag ends the block, and the rest is plain text: *)
VerificationTest[
    thinkingFormat[ "<think>a<think>b</think>c</think>" ],
    {
        thinkingThoughtsCell[ thinkingText[ "a<think>b" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "a<think>b" ] ],
        "\nc</think>"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-First-Closing-Tag-Wins"
]

(* Long thoughts are kept as a single string: *)
VerificationTest[
    thinkingThoughts[ "<think>" <> StringRepeat[ "word ", 2000 ] <> "</think>" ],
    TextData @ { s_String /; s === StringTrim @ StringRepeat[ "word ", 2000 ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Long-Thoughts"
]

(* Unicode in thoughts is kept as is: *)
VerificationTest[
    thinkingThoughts[ "<think>\:4f60\:597d \[Alpha] \|01f600</think>" ],
    TextData @ { "\:4f60\:597d \[Alpha] \|01f600" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unicode"
]

(* With "\r\n" line endings, the tags are recognized, and the text around them is the same as with "\n": *)
VerificationTest[
    thinkingFormat[ "Before\r\n<think>\r\nSome thoughts\r\n</think>\r\nAfter" ],
    {
        "Before\n",
        thinkingThoughtsCell[
            thinkingText[ "Some thoughts" ],
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            thinkingPreview[ "Some thoughts" ]
        ],
        "\n\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-CRLF"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Interaction With Other Blocks*)

(* Think tags inside a code block are part of the code: *)
VerificationTest[
    thinkingState @ {
        thinkingBoxesIn @ FormatMarkdown[ "```\n<think>x</think>\n```" ],
        FormatMarkdown[ "```\n<think>x</think>\n```" ]
    },
    {
        { },
        {
            Cell[
                BoxData @ TemplateBox[ { Cell[ "<think>x</think>", "ChatPreformatted", ___ ], "" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock",
                ___
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Inside-Code-Block"
]

(* Think tags inside inline code are part of the code: *)
VerificationTest[
    thinkingFormat[ "Use `<think>x</think>` tags" ],
    {
        "Use ",
        Cell[ BoxData @ TemplateBox[ { Cell[ "<think>x</think>", ___ ] }, "ChatCodeInlineTemplate" ], "ChatCodeActive", ___ ],
        " tags"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Inside-Inline-Code"
]

(* Line breaks between a think box and the block-level content around it: *)
VerificationTest[
    thinkingFormat[ "```python\nx=1\n```\n<think>x</think>\nBody" ],
    {
        Cell[ BoxData @ TemplateBox[ { _, "Python" }, "ChatCodeBlockTemplate" ], "ChatCodeBlock", ___ ],
        "\n",
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\nBody"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-After-Code-Block"
]

VerificationTest[
    thinkingFormat[ "<think>x</think>\n```python\nx=1\n```" ],
    {
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\n",
        Cell[ BoxData @ TemplateBox[ { _, "Python" }, "ChatCodeBlockTemplate" ], "ChatCodeBlock", ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Before-Code-Block"
]

VerificationTest[
    thinkingFormat[ "# Title\n<think>x</think>\nBody" ],
    {
        Cell[ BoxData @ PaneBox[ StyleBox[ "\"Title\"" | "Title", "Title", ___ ], ___ ], "InlineSection", ___ ],
        "\n",
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\nBody"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-After-Heading"
]

VerificationTest[
    thinkingFormat[ "<think>t</think>\n## Heading\ntext" ],
    {
        thinkingThoughtsCell[ thinkingText[ "t" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "t" ] ],
        "\n\n",
        Cell[ BoxData @ PaneBox[ StyleBox[ "\"Heading\"" | "Heading", "Section", ___ ], ___ ], "InlineSection", ___ ],
        "\ntext"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Before-Heading"
]

VerificationTest[
    thinkingFormat[ "<think>x</think>\n- a\n- b" ],
    {
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\n",
        Cell[ TextData @ { $$thinkingBullet, " a" }, "InlineItem" ],
        "\n",
        Cell[ TextData @ { $$thinkingBullet, " b" }, "InlineItem" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Before-List"
]

(* After a list, the box starts on the next line, with or without a blank line before the tag: *)
VerificationTest[
    {
        thinkingFormat[ "- a\n- b\n<think>x</think>\nBody" ],
        thinkingFormat[ "- a\n- b\n\n<think>x</think>\nBody" ]
    },
    ConstantArray[
        {
            Cell[ TextData @ { $$thinkingBullet, " a" }, "InlineItem" ],
            "\n",
            Cell[ TextData @ { $$thinkingBullet, " b" }, "InlineItem" ],
            "\n",
            thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
            "\n\nBody"
        },
        2
    ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-After-List"
]

VerificationTest[
    thinkingFormat[ "<think>x</think>\n| a | b |\n|---|---|\n| 1 | 2 |" ],
    {
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\n",
        Cell[ _BoxData, "TextTableForm", ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Before-Table"
]

VerificationTest[
    thinkingFormat[ "<think>x</think>\n---\nAfter" ],
    {
        thinkingThoughtsCell[ thinkingText[ "x" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] ],
        "\n\n",
        Cell[ _BoxData, "MarkdownDelimiter", ___ ],
        "\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Before-Delimiter"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Unterminated Tags*)

(* While streaming, a tag that hasn't been closed yet becomes a "StreamingThoughts" box that only shows a preview of the
   thoughts (their first line), and extends to the end of the text. The thoughts aren't formatted until they're
   finished: *)
VerificationTest[
    thinkingFormat[ "<think>Still going", "Streaming" ],
    { thinkingOpenerCell[ thinkingPreview[ "Still going" ] ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated"
]

VerificationTest[
    thinkingFormat[ "<thinking>Still going", "Streaming" ],
    { thinkingOpenerCell[ thinkingPreview[ "Still going" ] ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Thinking-Tag"
]

(* Right after the opening tag and a line break, there are no thoughts yet, so the preview is the "Thinking" label.
   The streaming box has no metadata, so summaries look the same: *)
VerificationTest[
    thinkingBoxes[ #, "Streaming" ] & /@ { "<think>\n", "<thinking>\n", "<think type='summary'>" },
    ConstantArray[ { { "StreamingThoughts", $thinkingActiveLabel } }, 3 ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Just-Opened"
]

(* The preview follows the thoughts as they are streamed, and stays on the first line once there is one: *)
VerificationTest[
    thinkingBoxes[ #, "Streaming" ] & /@ { "<think>\nFirst", "<think>\nFirst line", "<think>\nFirst line\nSecond" },
    {
        { { "StreamingThoughts", thinkingPreview[ "First" ] } },
        { { "StreamingThoughts", thinkingPreview[ "First line" ] } },
        { { "StreamingThoughts", thinkingPreview[ "First line" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Streaming-Preview"
]

(* Thoughts with headings (e.g. a reasoning summary that combines several reasoning items) show the most recent complete
   heading while streaming, and the first line once they're finished: *)
VerificationTest[
    {
        thinkingBoxes[ "<think type='summary'>**Planning**\n\nSome text.\n\n**Checking the formula**\n\nMore", "Streaming" ],
        thinkingBoxes[ "<think type='summary'>**Planning**\n\nSome text.\n\n**Checking the for", "Streaming" ],
        thinkingBoxes[ "<think>\n## Plan\ntext\nsome **bold** words\n### Details\nmore", "Streaming" ],
        thinkingBoxes[ "<think type='summary'>**Planning**\n\nSome text.\n\n**Checking the formula**\n\nMore</think>\nDone" ][[ All, 5 ]]
    },
    {
        { { "StreamingThoughts", thinkingPreview[ "Checking the formula" ] } },
        { { "StreamingThoughts", thinkingPreview[ "Planning" ] } },
        { { "StreamingThoughts", thinkingPreview[ "Details" ] } },
        { thinkingPreview[ "Planning" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Streaming-Latest-Heading"
]

(* In a finished response (e.g. a chat that was stopped), a tag that was never closed is shown like a closed one: a
   "ThoughtsOpener" box with formatted thoughts and the label of a closed tag, or an "EmptyThoughts" box if there are
   no thoughts: *)
VerificationTest[
    thinkingFormat /@ { "<think>Still going", "<thinking>Still **going**", "<think>\n" },
    {
        {
            thinkingThoughtsCell[
                thinkingText[ "Still going" ],
                $thinkingFallbackLabel,
                $thinkingLiteralMeta,
                thinkingPreview[ "Still going" ]
            ]
        },
        {
            thinkingThoughtsCell[
                TextData @ { "Still ", StyleBox[ "going", FontWeight -> Bold ] },
                $thinkingFallbackLabel,
                $thinkingLiteralMeta,
                thinkingPreview[ "Still going" ]
            ]
        },
        { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Finished"
]

(* A closed block followed by an unterminated one, while streaming and when finished: *)
VerificationTest[
    thinkingFormat[ "<think>A</think>\nMiddle\n<think>B", # ] & /@ { "Streaming", "Finished" },
    {
        {
            thinkingThoughtsCell[ thinkingText[ "A" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "A" ] ],
            "\n\nMiddle\n",
            thinkingOpenerCell @ thinkingPreview[ "B" ]
        },
        {
            thinkingThoughtsCell[ thinkingText[ "A" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "A" ] ],
            "\n\nMiddle\n",
            thinkingThoughtsCell[ thinkingText[ "B" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "B" ] ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Closed-Then-Unterminated"
]

(* An unterminated literal tag after a summary, while streaming and when finished. It doesn't get the summary's
   metadata. Once it's finished, the two blocks are one line break apart (see spaceWorkBlocks): *)
VerificationTest[
    thinkingFormat[ "<think type='summary' id='a'>A</think>\n<think>B", # ] & /@ { "Streaming", "Finished" },
    With[
        {
            summary = thinkingThoughtsCell[
                thinkingText[ "A" ],
                $thinkingFallbackLabel,
                thinkingMeta[ "Type" -> "Summary", "ID" -> "a" ],
                thinkingPreview[ "A" ]
            ]
        },
        {
            { summary, "\n\n", thinkingOpenerCell @ thinkingPreview[ "B" ] },
            {
                summary,
                "\n",
                thinkingThoughtsCell[ thinkingText[ "B" ], $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "B" ] ]
            }
        }
    ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-Summary-Then-Unterminated-Literal"
]

(* While streaming, a summary in progress only shows its preview, even when it has a stored duration. When finished,
   it gets the label of a closed summary with that duration: *)
VerificationTest[
    thinkingState[
        thinkingBoxesIn @ FormatMarkdown[ "<think type='summary' id='a'>x", # ],
        None,
        None,
        <| "a" -> <| "Duration" -> 12.6 |> |>
    ] & /@ { "Streaming", "Finished" },
    {
        { { "StreamingThoughts", thinkingPreview[ "x" ] } },
        {
            {
                "ThoughtsOpener",
                TextData @ { "x" },
                thinkingSecondsLabel @ 13,
                thinkingMeta[ "Type" -> "Summary", "ID" -> "a", "Duration" -> 12.6 ],
                thinkingPreview[ "x" ]
            }
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Summary-Duration"
]

(* Formatting a streaming thinking box starts the timer for literal tags (if it hasn't started yet), and leaves the
   end time alone. Summaries in progress start it too. When finished, an unterminated literal tag sets the end time
   like a closed one (see Thinking-Label-Literal-Sets-End-Timer), and doesn't start the timer: *)
VerificationTest[
    {
        thinkingState[
            FormatMarkdown[ "<think>x", "Streaming" ];
            { NumberQ @ Wolfram`Chatbook`Common`$thinkingStart, Wolfram`Chatbook`Common`$thinkingEnd }
        ],
        thinkingState[
            FormatMarkdown[ "<think>x", "Streaming" ];
            { Wolfram`Chatbook`Common`$thinkingStart, Wolfram`Chatbook`Common`$thinkingEnd },
            5.,
            None
        ],
        thinkingState[
            FormatMarkdown[ "<think type='summary' id='a'>x", "Streaming" ];
            NumberQ @ Wolfram`Chatbook`Common`$thinkingStart
        ],
        thinkingState[
            FormatMarkdown[ "<think>x", "Finished" ];
            { Wolfram`Chatbook`Common`$thinkingStart, NumberQ @ Wolfram`Chatbook`Common`$thinkingEnd }
        ]
    },
    { { True, None }, { 5., None }, True, { None, True } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Starts-Timer"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Empty Thoughts*)

(* Closed tags with only whitespace inside show only the label, in an "EmptyThoughts" box with the "ThoughtsOpener"
   cell style: *)
VerificationTest[
    thinkingFormat /@ { "<think> </think>", "<thinking>\n\n</thinking>" },
    {
        { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] },
        { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Empty-Whitespace"
]

VerificationTest[
    thinkingFormat[ "<think>\n\n</think>\nAnswer" ],
    { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ], "\n\nAnswer" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Empty-Then-Text"
]

(* Empty thoughts get the same labels as other closed tags: *)
VerificationTest[
    {
        thinkingState[ NormalizeTextData @ FormatMarkdown[ "<think>\n</think>\nAnswer" ], 10., 13. ],
        thinkingState[
            NormalizeTextData @ FormatMarkdown[ "<think type='summary' id='a'>\n</think>\nAnswer" ],
            None,
            None,
            <| "a" -> <| "Duration" -> 12.6 |> |>
        ]
    },
    {
        { thinkingEmptyCell[ thinkingSecondsLabel @ 3, $thinkingLiteralMeta ], "\n\nAnswer" },
        {
            thinkingEmptyCell[ thinkingSecondsLabel @ 13, thinkingMeta[ "Type" -> "Summary", "ID" -> "a", "Duration" -> 12.6 ] ],
            "\n\nAnswer"
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Empty-Labels"
]

(* Summary tags may have no content at all (a reasoning item without a summary still gets a tag to hold its
   signature). For literal tags with no content, see Thinking-Empty-No-Content: *)
VerificationTest[
    thinkingFormat /@ { "<think type='summary' id='a'></think>\nAnswer", "<think type='summary'>\n</think>\nAnswer" },
    {
        { thinkingEmptyCell[ $thinkingFallbackLabel, thinkingMeta[ "Type" -> "Summary", "ID" -> "a" ] ], "\n\nAnswer" },
        { thinkingEmptyCell[ $thinkingFallbackLabel, thinkingMeta[ "Type" -> "Summary" ] ], "\n\nAnswer" }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Empty-Summary"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Attributes and Metadata*)

(* Attributes that don't mark a reasoning summary (including unquoted values, which aren't parsed) give literal
   metadata: *)
VerificationTest[
    thinkingBoxes /@ {
        "<think >x</think>",
        "<think foo='bar'>x</think>",
        "<think type='other' id='a'>x</think>",
        "<think id='a'>x</think>",
        "<think type=summary id=a>x</think>"
    },
    ConstantArray[
        { { "ThoughtsOpener", TextData @ { "x" }, $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "x" ] } },
        5
    ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-Attributes-Literal"
]

(* type='summary' marks a reasoning summary. The ID is kept even if no reasoning data is stored for it: *)
VerificationTest[
    thinkingBoxes /@ {
        "<think type='summary' id='abc'>x</think>",
        "<think type=\"summary\" id=\"abc\">x</think>",
        "<think TYPE='SUMMARY' ID='abc'>x</think>",
        "<think\ntype = 'summary'\tid='abc'>x</think>",
        "<THINK type='summary' id='abc'>x</THINK>"
    },
    ConstantArray[
        {
            {
                "ThoughtsOpener",
                TextData @ { "x" },
                $thinkingFallbackLabel,
                thinkingMeta[ "Type" -> "Summary", "ID" -> "abc" ],
                thinkingPreview[ "x" ]
            }
        },
        5
    ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-Summary-Attributes"
]

(* A summary without an ID: *)
VerificationTest[
    thinkingBoxes[ "<think type='summary'>x</think>" ],
    { { "ThoughtsOpener", TextData @ { "x" }, $thinkingFallbackLabel, thinkingMeta[ "Type" -> "Summary" ], thinkingPreview[ "x" ] } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Summary-No-ID"
]

(* An empty ID is still an ID: *)
VerificationTest[
    thinkingState[
        thinkingBoxesIn @ FormatMarkdown[ "<think type='summary' id=''>x</think>" ],
        None,
        None,
        <| "" -> <| "Duration" -> 12.6 |> |>
    ],
    {
        {
            "ThoughtsOpener",
            TextData @ { "x" },
            thinkingSecondsLabel @ 13,
            thinkingMeta[ "Type" -> "Summary", "ID" -> "", "Duration" -> 12.6 ],
            thinkingPreview[ "x" ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Summary-Empty-ID"
]

(* Only the known keys of the stored reasoning data are copied into the metadata: *)
VerificationTest[
    thinkingState[
        thinkingBoxesIn @ FormatMarkdown[ "<think type='summary' id='abc'>x</think>" ],
        None,
        None,
        <|
            "abc" -> <|
                "Signature" -> ByteArray @ { 1, 2 },
                "CallID"    -> "rs_1",
                "Service"   -> "OpenAI",
                "Model"     -> "gpt",
                "Duration"  -> 7.4,
                "Extra"     -> 1
            |>
        |>
    ],
    {
        {
            "ThoughtsOpener",
            TextData @ { "x" },
            thinkingSecondsLabel @ 7,
            thinkingMeta[
                "Type"      -> "Summary",
                "ID"        -> "abc",
                "Signature" -> ByteArray @ { 1, 2 },
                "CallID"    -> "rs_1",
                "Service"   -> "OpenAI",
                "Model"     -> "gpt",
                "Duration"  -> 7.4
            ],
            thinkingPreview[ "x" ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Summary-Stored-Data"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Labels*)

(* Summary labels use the stored duration, rounded (half to even) with a minimum of one second. Durations that
   aren't numbers give the fallback label: *)
VerificationTest[
    Map[
        thinkingState[
            thinkingBoxesIn[ FormatMarkdown[ "<think type='summary' id='a'>x</think>" ] ][[ 1, 3 ]],
            None,
            None,
            <| "a" -> # |>
        ] &,
        {
            <| "Duration" -> 0 |>,
            <| "Duration" -> 0.3 |>,
            <| "Duration" -> 1.5 |>,
            <| "Duration" -> 2.5 |>,
            <| "Duration" -> 61 |>,
            <| "Duration" -> Missing[ "NotAvailable" ] |>,
            <| "Duration" -> "5" |>,
            <| "Signature" -> ByteArray @ { 1 } |>
        }
    ],
    {
        $thinkingOneSecondLabel,
        $thinkingOneSecondLabel,
        thinkingSecondsLabel @ 2,
        thinkingSecondsLabel @ 2,
        thinkingSecondsLabel @ 61,
        $thinkingFallbackLabel,
        $thinkingFallbackLabel,
        $thinkingFallbackLabel
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Label-Summary-Durations"
]

(* Literal tags are timed from $thinkingStart (set when a streaming thinking box is first formatted) to $thinkingEnd
   (set when a closed box is first formatted), with the same rounding: *)
VerificationTest[
    Map[
        thinkingState[ thinkingBoxesIn[ FormatMarkdown[ "<think>x</think>" ] ][[ 1, 3 ]], #[[ 1 ]], #[[ 2 ]] ] &,
        { { 100., 105.4 }, { 100., 100.2 }, { 100., 101.6 }, { None, 105. } }
    ],
    { thinkingSecondsLabel @ 5, $thinkingOneSecondLabel, thinkingSecondsLabel @ 2, $thinkingFallbackLabel },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Label-Literal-Timers"
]

(* Formatting a closed literal tag sets the end time if it isn't set yet, and keeps it otherwise. Summaries don't
   change the timers: *)
VerificationTest[
    {
        thinkingState[ FormatMarkdown[ "<think>x</think>" ]; NumberQ @ Wolfram`Chatbook`Common`$thinkingEnd ],
        thinkingState[ FormatMarkdown[ "<think>x</think>" ]; Wolfram`Chatbook`Common`$thinkingEnd, 100., 103. ],
        thinkingState[
            FormatMarkdown[ "<think type='summary' id='a'>x</think>" ];
            { Wolfram`Chatbook`Common`$thinkingStart, Wolfram`Chatbook`Common`$thinkingEnd },
            100.,
            None
        ]
    },
    { True, 103., { 100., None } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Label-Literal-Sets-End-Timer"
]

(* There is only one pair of timers per response, so every literal block gets the same time. Summaries use their own
   durations: *)
VerificationTest[
    {
        thinkingState[ thinkingBoxesIn[ FormatMarkdown[ "<think>A</think>\nB\n<think>C</think>" ] ][[ All, 3 ]], 10., 13. ],
        thinkingState[
            thinkingBoxesIn[ FormatMarkdown[ "<think type='summary' id='a'>A</think>\nB\n<think>C</think>" ] ][[ All, 3 ]],
            10.,
            13.,
            <| "a" -> <| "Duration" -> 30. |> |>
        ]
    },
    {
        { thinkingSecondsLabel @ 3, thinkingSecondsLabel @ 3 },
        { thinkingSecondsLabel @ 30, thinkingSecondsLabel @ 3 }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Label-Multiple-Blocks"
]

(* The "Thinking" label of streaming thoughts is shown next to their progress indicator, so in every language it has no
   ellipsis of its own (#2044): *)
VerificationTest[
    Map[
        Lookup[
            Association @ ToExpression @ First @ StringCases[
                ReadString @ #,
                "@@resource ChatbookStrings" ~~ WhitespaceCharacter... ~~ rules: Shortest[ "{" ~~ ___ ~~ "}" ] :> rules,
                1
            ],
            "FormattingThinkingActive"
        ] &,
        FileNames[
            "ChatbookStrings.tr",
            FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "TextResources" },
            2
        ]
    ],
    { _String? (StringFreeQ[ #, "\[Ellipsis]" | "..." ] &) .. },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Label-Active-No-Ellipsis"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Preview*)

(* The preview is the first line of the thoughts as plain text, given as the boxes of a string: *)
VerificationTest[
    thinkingBoxes[ "<think>Plain first line\nSecond line</think>" ],
    {
        {
            "ThoughtsOpener",
            TextData @ { "Plain first line\nSecond line" },
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            "\"Plain first line\""
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-First-Line"
]

(* Reasoning summaries usually start with a bold heading. The preview is the heading without the bold markers, while
   the thoughts keep the bold formatting. The preview is the same while streaming: *)
VerificationTest[
    {
        thinkingBoxes[ "<think type='summary' id='a'>**Evaluating image boundaries**\n\nI'm thinking...</think>" ],
        thinkingBoxes[ "<think type='summary' id='a'>**Evaluating image boundaries**\n\nI'm thin", "Streaming" ]
    },
    {
        {
            {
                "ThoughtsOpener",
                TextData @ { StyleBox[ "Evaluating image boundaries", FontWeight -> Bold ], "\n\nI'm thinking..." },
                $thinkingFallbackLabel,
                thinkingMeta[ "Type" -> "Summary", "ID" -> "a" ],
                thinkingPreview[ "Evaluating image boundaries" ]
            }
        },
        { { "StreamingThoughts", thinkingPreview[ "Evaluating image boundaries" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Bold-Heading"
]

(* Leading blank lines, and whitespace around the first line, are skipped: *)
VerificationTest[
    {
        thinkingBoxes[ "<think>\n\n  \n\t\n  Real first line  \nnext</think>" ][[ 1, 5 ]],
        thinkingBoxes[ "<think>\n\n  \n  Real first", "Streaming" ]
    },
    { thinkingPreview[ "Real first line" ], { { "StreamingThoughts", thinkingPreview[ "Real first" ] } } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Skips-Blank-Lines"
]

(* A heading marker at the start of the line is removed, and so are bold markers anywhere in the line (pairs of "**"
   that the formatter makes bold, and the start of a bold heading that is still streaming), but not a single "**": *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`thoughtsPreview /@ {
        "### Heading\ntext",
        "# Title",
        "## **Bold** heading",
        "Some **bold** and **more**\nnext",
        "**Evaluating ima",
        "The user wants 2**10 in Python."
    },
    { "Heading", "Title", "Bold heading", "Some bold and more", "Evaluating ima", "The user wants 2**10 in Python." },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Heading-And-Bold-Markers"
]

(* Markdown escapes give the escaped characters (so escaped "#" and "**" stay). Other markdown, and a "#" that doesn't
   start a heading, are left as they are: *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`thoughtsPreview /@ {
        "Use `Prime[5]` and *this*",
        "a \\* b \\_c\\_ \\$5",
        "\\# not a heading, \\*\\*not bold\\*\\*",
        "Step #2: see [docs](https://a.com)",
        "#1 priority"
    },
    {
        "Use `Prime[5]` and *this*",
        "a * b _c_ $5",
        "# not a heading, **not bold**",
        "Step #2: see [docs](https://a.com)",
        "#1 priority"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Other-Markdown-Kept"
]

(* Lines longer than 35 characters are cut to 35 characters, trimmed, and followed by an ellipsis: *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`thoughtsPreview /@ {
        StringRepeat[ "x", 35 ],
        StringRepeat[ "x", 36 ] <> "\nnext",
        StringRepeat[ "word ", 30 ]
    },
    {
        StringRepeat[ "x", 35 ],
        StringRepeat[ "x", 35 ] <> "\[Ellipsis]",
        StringTrim @ StringRepeat[ "word ", 7 ] <> "\[Ellipsis]"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Truncated"
]

(* Thoughts with no text have no preview (the streaming box shows the "Thinking" label instead, see
   Thinking-Unterminated-Just-Opened): *)
VerificationTest[
    Wolfram`Chatbook`Formatting`Private`thoughtsPreview /@ { "", " \n\t\n " },
    { "", "" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-No-Text"
]

(* Finished thoughts whose first line has no text after the markers are removed show the label in place of the
   preview, so the collapsed row isn't empty: *)
VerificationTest[
    thinkingBoxes[ "<think>**\nreal text</think>\nAnswer" ],
    { { "ThoughtsOpener", TextData @ { "**\nreal text" }, $thinkingFallbackLabel, $thinkingLiteralMeta, $thinkingFallbackLabel } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Preview-Empty-Uses-Label"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Thoughts Formatting*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Markdown*)

(* Markdown inside the thoughts is formatted like other chat output: *)
VerificationTest[
    thinkingThoughts[ "<think>**Bold** and *italic* and ~~strike~~</think>" ],
    TextData @ {
        StyleBox[ "Bold", FontWeight -> Bold ],
        " and ",
        StyleBox[ "italic", FontSlant -> Italic ],
        " and ",
        StyleBox[ "strike", FontVariations -> { "StrikeThrough" -> True } ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Inline-Styles"
]

VerificationTest[
    thinkingThoughts[ "<think>Plan:\n- one\n- two\n  - sub</think>" ],
    TextData @ {
        "Plan:\n",
        Cell[ TextData @ { $$thinkingBullet, " one" }, "InlineItem" ],
        "\n",
        Cell[ TextData @ { $$thinkingBullet, " two" }, "InlineItem" ],
        "\n",
        Cell[ TextData @ { "  ", $$thinkingBullet, " sub" }, "InlineSubitem" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Bullets"
]

(* The thoughts are trimmed, so a list at the start has no line break before it: *)
VerificationTest[
    thinkingThoughts[ "<think>\n- a\n- b\n</think>" ],
    TextData @ {
        Cell[ TextData @ { $$thinkingBullet, " a" }, "InlineItem" ],
        "\n",
        Cell[ TextData @ { $$thinkingBullet, " b" }, "InlineItem" ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Starts-With-List"
]

VerificationTest[
    thinkingThoughts[ "<think>\n\n  indented first\nsecond  \n\n</think>" ],
    TextData @ { "indented first\nsecond" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Trimmed"
]

VerificationTest[
    thinkingThoughts[ "<think>## Heading\ntext</think>" ],
    TextData @ {
        Cell[
            BoxData @ PaneBox[ StyleBox[ "\"Heading\"" | "Heading", "Section", ___, FontSize -> 22, ___ ], ___ ],
            "InlineSection",
            ___
        ],
        "\ntext"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Heading"
]

VerificationTest[
    thinkingThoughts[ "<think>Use `Prime[5]` and `foo bar`</think>" ],
    TextData @ {
        "Use ",
        Cell[ BoxData @ RowBox @ { "Prime", "[", "5", "]" }, "InlineWL", ___ ],
        " and ",
        Cell[ BoxData @ TemplateBox[ { Cell[ "foo bar", ___ ] }, "ChatCodeInlineTemplate" ], "ChatCodeActive", ___ ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Inline-Code"
]

VerificationTest[
    thinkingThoughts[ "<think>Compute $$x^2$$ and \\(y\\)</think>" ],
    TextData @ {
        "Compute ",
        Cell @ BoxData @ FormBox[
            TemplateBox[ KeyValuePattern @ { "input" -> "x^2", "state" -> "Boxes" }, "TeXAssistantTemplate" ],
            TraditionalForm
        ],
        " and ",
        Cell @ BoxData @ FormBox[
            TemplateBox[ KeyValuePattern @ { "input" -> "y", "state" -> "Boxes" }, "TeXAssistantTemplate" ],
            TraditionalForm
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Math"
]

(* Single dollar signs around prices are not math: *)
VerificationTest[
    thinkingThoughts[ "<think>costs $5 and $10</think>" ],
    TextData @ { "costs $5 and $10" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Dollar-Signs"
]

(* Underscores inside names are not emphasis: *)
VerificationTest[
    thinkingThoughts[ "<think>use snake_case_name and _emph_</think>" ],
    TextData @ { "use snake_case_name and ", StyleBox[ "emph", FontSlant -> Italic ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Underscores"
]

VerificationTest[
    thinkingThoughts[ "<think>| a | b |\n|---|---|\n| 1 | 2 |</think>" ],
    TextData @ { Cell[ _BoxData, "TextTableForm", ___ ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Table"
]

VerificationTest[
    thinkingThoughts[ "<think>> quoted\ntext</think>" ],
    TextData @ {
        Cell[ BoxData @ GridBox[ { { PaneBox[ "\"quoted\"" | "quoted", ___ ] } }, ___ ], "BlockQuote", ___ ],
        s_String /; StringTrim @ s === "text"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Block-Quote"
]

VerificationTest[
    thinkingThoughts[ "<think>a\n\n---\n\nb</think>" ],
    TextData @ { "a\n", Cell[ _BoxData, "MarkdownDelimiter", ___ ], "\nb" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Delimiter"
]

VerificationTest[
    thinkingThoughts[ "<think>See [docs](https://reference.wolfram.com/language/ref/Plus.html)</think>" ],
    TextData @ {
        "See ",
        ButtonBox[
            "docs",
            OrderlessPatternSequence[
                BaseStyle  -> "Hyperlink",
                ButtonData -> { URL[ "https://reference.wolfram.com/language/ref/Plus.html" ], None },
                ___
            ]
        ]
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Hyperlink"
]

(* Markdown escapes and HTML entities in thoughts: *)
VerificationTest[
    thinkingThoughts /@ { "<think>a \\* b \\_c\\_</think>", "<think>fish &amp; chips</think>" },
    { TextData @ { "a * b _c_" }, TextData @ { "fish & chips" } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Escapes"
]

(* HTML entities are decoded with the rest of the text, and not again when the thoughts are formatted, or in the
   preview: *)
VerificationTest[
    {
        FormatMarkdown[ "a &amp;amp; b <think>c &amp;amp; d</think>" ][[ 1 ]],
        thinkingThoughts[ "a &amp;amp; b <think>c &amp;amp; d</think>" ],
        thinkingThoughts[ "<think>c &amp;lt; d", "Finished" ],
        thinkingBoxes[ "<think>c &amp;lt; d", "Streaming" ]
    },
    {
        "a &amp; b ",
        TextData @ { "c &amp; d" },
        TextData @ { "c &lt; d" },
        { { "StreamingThoughts", thinkingPreview[ "c &lt; d" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Entities-Decoded-Once"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Code Blocks*)

(* Code blocks in thoughts are formatted as code blocks. While streaming they use the cheaper preformatted display: *)
VerificationTest[
    {
        thinkingThoughts[ "<think>```python\nprint(1)\n```</think>", "Finished" ],
        thinkingThoughts[ "<think>```python\nprint(1)\n```</think>", "Streaming" ]
    },
    {
        TextData @ {
            Cell[
                BoxData @ TemplateBox[ { c_ /; ! FreeQ[ c, Cell[ "print(1)", "ExternalLanguage", ___ ] ], "Python" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock",
                ___
            ]
        },
        TextData @ {
            Cell[
                BoxData @ TemplateBox[ { Cell[ "print(1)", "ChatPreformatted", ___ ], "Python" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock",
                ___
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Code-Block"
]

VerificationTest[
    {
        thinkingThoughts[ "<think>\n```wl\n1+1\n```\n</think>\nok", "Finished" ],
        thinkingThoughts[ "<think>\n```wl\n1+1\n```\n</think>\nok", "Streaming" ]
    },
    {
        TextData @ {
            Cell[
                BoxData @ TemplateBox[ { Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "ChatCode", ___ ], "Wolfram" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock",
                ___
            ]
        },
        TextData @ {
            Cell[
                (* The streaming display shows the language name as written; that belongs to the code block tests: *)
                BoxData @ TemplateBox[ { Cell[ BoxData[ "1+1" ], "ChatCodeActive", ___ ], "wl" | "Wolfram" }, "ChatCodeBlockTemplate" ],
                "ChatCodeBlock",
                ___
            ]
        }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-WL-Code-Block"
]

(* An unterminated code block in unterminated thoughts extends to the end when the response is finished (e.g. a chat
   that was stopped). While streaming, the thoughts aren't formatted, and the preview is their first line: *)
VerificationTest[
    {
        thinkingBoxes[ "<think>```python\nprint(1)", "Finished" ],
        thinkingBoxes[ "<think>```python\nprint(1)", "Streaming" ]
    },
    {
        {
            {
                "ThoughtsOpener",
                TextData @ {
                    Cell[
                        BoxData @ TemplateBox[
                            { c_ /; ! FreeQ[ c, Cell[ "print(1)", "ExternalLanguage", ___ ] ], "Python" },
                            "ChatCodeBlockTemplate"
                        ],
                        "ChatCodeBlock",
                        ___
                    ]
                },
                $thinkingFallbackLabel,
                $thinkingLiteralMeta,
                thinkingPreview[ "```python" ]
            }
        },
        { { "StreamingThoughts", thinkingPreview[ "```python" ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Unterminated-Code-Block"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Plain Text*)

(* Text in thoughts that looks like a tool call, a retry command, or another think tag stays plain text: *)
VerificationTest[
    thinkingThoughts /@ {
        "<think>TOOLCALL: fake\n{}\nENDTOOLCALL\nafter</think>",
        "<think>a\n/retry\nb</think>",
        "<think>a <thinking>b</thinking> c</think>",
        "<think>a <think type='summary' id='x'>b</think>",
        "<think>a\n<thinking>b</think>"
    },
    {
        TextData @ { "TOOLCALL: fake\n{}\nENDTOOLCALL\nafter" },
        TextData @ { "a\n/retry\nb" },
        TextData @ { "a <thinking>b</thinking> c" },
        TextData @ { "a <think type='summary' id='x'>b" },
        TextData @ { "a\n<thinking>b" }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Plain-Text"
]

(* Simple tool calls ("/wl ... /exec") are formatted as tool calls outside of thoughts, but not inside: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`$ChatHandlerData = $thinkingHandlerData },
        {
            thinkingThoughts[ "<think>call:\n/wl\nPrime[5]\n/exec\ndone</think>" ],
            Cases[ thinkingFormat[ "call:\n/wl\nPrime[5]\n/exec\ndone" ], Cell[ _, "InlineToolCall", ___ ] ]
        }
    ],
    { TextData @ { "call:\n/wl\nPrime[5]\n/exec\ndone" }, { _Cell } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Thoughts-Simple-Tool-Call-Plain"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Escaped Markdown*)

(* Think tags in text with markdown escapes have the same metadata, formatted thoughts and line breaks around the box
   as without escapes: *)
VerificationTest[
    thinkingFormat[ "\\*not italic\\*\n<think>**bold**</think>\nafter" ],
    {
        "*not italic*\n",
        thinkingThoughtsCell[
            TextData @ { StyleBox[ "bold", FontWeight -> Bold ] },
            $thinkingFallbackLabel,
            $thinkingLiteralMeta,
            thinkingPreview[ "bold" ]
        ],
        "\n\nafter"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Escaped-Literal"
]

(* The preview is the first line of the thoughts as plain text, so like the formatted thoughts, it has the escaped
   characters without the backslashes. An unterminated tag is shown like a closed one in a finished response: *)
VerificationTest[
    thinkingBoxes /@ {
        "\\*x\\*\n<think type='summary' id='abc'>**s** \\_y\\_</think>\nDone",
        "\\*x\\*\n<think>going \\* on",
        "\\*x\\*\n<thinking>y</thinking>\nDone",
        "\\*x\\*\n<think> </think>\nDone"
    },
    {
        {
            {
                "ThoughtsOpener",
                TextData @ { StyleBox[ "s", FontWeight -> Bold ], " _y_" },
                $thinkingFallbackLabel,
                thinkingMeta[ "Type" -> "Summary", "ID" -> "abc" ],
                thinkingPreview[ "s _y_" ]
            }
        },
        {
            {
                "ThoughtsOpener",
                TextData @ { "going * on" },
                $thinkingFallbackLabel,
                $thinkingLiteralMeta,
                thinkingPreview[ "going * on" ]
            }
        },
        { { "ThoughtsOpener", TextData @ { "y" }, $thinkingFallbackLabel, $thinkingLiteralMeta, thinkingPreview[ "y" ] } },
        { { "EmptyThoughts", "", $thinkingFallbackLabel, $thinkingLiteralMeta } }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Escaped-Tag-Types"
]

(* In the streaming display, an unterminated tag only shows the preview, without the backslashes of its escapes: *)
VerificationTest[
    thinkingBoxes[ "\\*x\\*\n<think>going \\* on", "Streaming" ],
    { { "StreamingThoughts", thinkingPreview[ "going * on" ] } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Escaped-Streaming"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming*)

(* Without code blocks in the thoughts, closed and empty think boxes are the same while streaming (unterminated ones
   aren't, see Unterminated Tags): *)
VerificationTest[
    Map[
        thinkingFormat[ #, "Streaming" ] === thinkingFormat[ #, "Finished" ] &,
        {
            "Before\n<think>\nSome **thoughts**\n- item\n</think>\nAfter",
            "<think type='summary' id='abc'>Summary</think>\nDone",
            "<think>\n</think>\nDone"
        }
    ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Streaming-Same-As-Finished"
]

VerificationTest[
    thinkingState[ thinkingBoxesIn @ FormatMarkdown[ "<think>x</think>\nDone", "Streaming" ], 10., 13. ],
    { { "ThoughtsOpener", TextData @ { "x" }, thinkingSecondsLabel @ 3, $thinkingLiteralMeta, thinkingPreview[ "x" ] } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Streaming-Label"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Serialization*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Literal Tags*)

(* Literal think boxes serialize as <think> tags, with the thoughts on their own lines, followed by a blank line: *)
VerificationTest[
    thinkingRoundTrip[ "<think>\nLiteral thoughts\n</think>\nThe answer." ],
    "<think>\nLiteral thoughts\n</think>\n\nThe answer.",
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Literal"
]

(* <thinking> tags, other letter cases, and attributes that don't mark a summary are all written as <think>: *)
VerificationTest[
    thinkingRoundTrip /@ {
        "<thinking>Literal thoughts</thinking>\nDone",
        "<THINKING>Literal thoughts</THINKING>\nDone",
        "<think foo='bar'>Literal thoughts</think>\nDone"
    },
    ConstantArray[ "<think>\nLiteral thoughts\n</think>\n\nDone", 3 ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Normalized-Tags"
]

(* In a finished response, an unterminated tag is written as a closed tag: *)
VerificationTest[
    thinkingRoundTrip /@ { "<think>Still going", "<think>\n" },
    { "<think>\nStill going\n</think>", "<think>\n\n</think>" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Unterminated"
]

VerificationTest[
    thinkingRoundTrip[ "<think>\n\n</think>\nAnswer" ],
    "<think>\n\n</think>\n\nAnswer",
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Empty-Literal"
]

VerificationTest[
    thinkingRoundTrip[ "<think>A</think>\nMiddle\n<think>B</think>\nEnd" ],
    "<think>\nA\n</think>\n\nMiddle\n<think>\nB\n</think>\n\nEnd",
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Multiple"
]

VerificationTest[
    thinkingRoundTrip[ "Hello <think>x</think> world" ],
    s_String /; StringMatchQ[ s, "Hello <think>\nx\n</think>\n\n" ~~ " "... ~~ "world" ],
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Mid-Paragraph"
]

VerificationTest[
    thinkingRoundTrip[ "<think>\nLiteral thoughts\n</think>\nThe answer.", "Streaming" ],
    "<think>\nLiteral thoughts\n</think>\n\nThe answer.",
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Streaming"
]

(* While streaming, the box of an unterminated tag only holds a preview, so it's written as "" (closed tags are still
   written back): *)
VerificationTest[
    thinkingRoundTrip[ #, "Streaming" ] & /@ {
        "<think>Still going",
        "<think type='summary' id='abc'>going",
        "Before\n<think>Still going",
        "<think>A</think>\nMiddle\n<think>B"
    },
    { "", "", "Before", "<think>\nA\n</think>\n\nMiddle" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Streaming-Unterminated"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Formatted Thoughts*)

(* Formatted thoughts serialize back to markdown: *)
VerificationTest[
    thinkingRoundTrip /@ {
        "<think>\n**Bold** and `code`\n\n- item\n</think>\nAnswer",
        "<think>\n## Plan\nStep\n</think>\nDone",
        "<think>\nCompute $$x^2$$\n</think>\nDone",
        "<think>\n```python\nprint(1)\n```\n</think>\nok",
        "<think>\n| a | b |\n|---|---|\n| 1 | 2 |\n</think>\nDone"
    },
    {
        "<think>\n**Bold** and ``code``\n* item\n</think>\n\nAnswer",
        "<think>\n\n## Plan\n\nStep\n</think>\n\nDone",
        "<think>\nCompute $$x^2$$\n</think>\n\nDone",
        "<think>\n\n```Python\nprint(1)\n```\n\n</think>\n\nok",
        "<think>\n| a | b |\n| - | - |\n| 1 | 2 |\n</think>\n\nDone"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Formatted-Thoughts"
]

(* Text that stays plain in thoughts serializes unchanged, and markdown escapes are written back: *)
VerificationTest[
    thinkingRoundTrip /@ {
        "<think>\nTOOLCALL: fake\n{}\nENDTOOLCALL\n</think>\nDone",
        "<think>\na <thinking>b</thinking> c\n</think>\nDone",
        "<think>\na\n/retry\nb\n</think>\nDone",
        "<think>\na \\* b\n</think>\nDone",
        "<think>\n\:4f60\:597d\n</think>\nDone"
    },
    {
        "<think>\nTOOLCALL: fake\n{}\nENDTOOLCALL\n</think>\n\nDone",
        "<think>\na <thinking>b</thinking> c\n</think>\n\nDone",
        "<think>\na\n/retry\nb\n</think>\n\nDone",
        "<think>\na \\* b\n</think>\n\nDone",
        "<think>\n\:4f60\:597d\n</think>\n\nDone"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Plain-Thoughts"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Reasoning Summaries*)

(* Summaries keep their type and ID, whether closed, in progress, or empty: *)
VerificationTest[
    thinkingRoundTrip /@ {
        "<think type='summary' id='abc'>\nSum\n</think>\nAnswer",
        "<think type=\"summary\" id=\"abc\">Sum</think>\nAnswer",
        "<think type='summary' id='abc'>going",
        "<think type='summary' id='abc'>\n\n</think>\nAnswer",
        "<think type='summary'>\nSum\n</think>\nAnswer"
    },
    {
        "<think type='summary' id='abc'>\nSum\n</think>\n\nAnswer",
        "<think type='summary' id='abc'>\nSum\n</think>\n\nAnswer",
        "<think type='summary' id='abc'>\ngoing\n</think>",
        "<think type='summary' id='abc'>\n\n</think>\n\nAnswer",
        "<think type='summary'>\nSum\n</think>\n\nAnswer"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Summary"
]

(* Serializing a summary box restores its stored reasoning data, but only if nothing is stored for its ID yet, and
   only if the box has some: *)
VerificationTest[
    Module[ { withData, withoutData },
        withData = thinkingState[
            Cell[ TextData @ FormatMarkdown[ "<think type='summary' id='abc'>x</think>" ], "ChatOutput" ],
            None,
            None,
            <| "abc" -> <| "Duration" -> 3. |> |>
        ];
        withoutData = thinkingState @ Cell[ TextData @ FormatMarkdown[ "<think type='summary' id='abc'>x</think>" ], "ChatOutput" ];
        {
            thinkingState[ { CellToString @ withData, Wolfram`Chatbook`Common`$reasoningData } ],
            thinkingState[
                { CellToString @ withData, Wolfram`Chatbook`Common`$reasoningData },
                None,
                None,
                <| "abc" -> <| "Duration" -> 9. |> |>
            ],
            thinkingState[ { CellToString @ withoutData, Wolfram`Chatbook`Common`$reasoningData } ]
        }
    ],
    {
        { "<think type='summary' id='abc'>\nx\n</think>", <| "abc" -> <| "Duration" -> 3. |> |> },
        { "<think type='summary' id='abc'>\nx\n</think>", <| "abc" -> <| "Duration" -> 9. |> |> },
        { "<think type='summary' id='abc'>\nx\n</think>", <| |> }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-RoundTrip-Summary-Restores-Data"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Boxes*)

(* Serialization uses the template box arguments: the label and the preview are ignored, the thoughts can be TextData or
   a string, and the metadata determines the tag: *)
VerificationTest[
    CellToString @ Cell[
        TextData @ {
            Cell[
                BoxData @ TemplateBox[
                    {
                        TextData @ { StyleBox[ "Bold", FontWeight -> Bold ], " text" },
                        "any label",
                        <| "Type" -> "Literal" |>,
                        "\"any preview\""
                    },
                    "ThoughtsOpener"
                ],
                "ThoughtsOpener"
            ],
            Cell[ BoxData @ TemplateBox[ { "", "any label", <| "Type" -> "Summary" |> }, "EmptyThoughts" ], "ThoughtsOpener" ],
            "\nAnswer"
        },
        "ChatOutput"
    ],
    "<think>\n**Bold** text\n</think>\n<think type='summary'>\n\n</think>\n\nAnswer",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Serialize-Boxes"
]

(* Chats saved by earlier versions can have "ThinkingOpener" boxes with the thoughts, a label and metadata (like the
   other boxes, but with no preview), which are written like the other boxes: *)
VerificationTest[
    CellToString @ Cell[
        TextData @ {
            Cell[
                BoxData @ TemplateBox[
                    { TextData @ { StyleBox[ "Bold", FontWeight -> Bold ], " text" }, "any label", <| "Type" -> "Literal" |> },
                    "ThinkingOpener"
                ],
                "ThinkingOpener"
            ],
            "\nAnswer"
        },
        "ChatOutput"
    ],
    "<think>\n**Bold** text\n</think>\n\nAnswer",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Serialize-Legacy-Thinking-Box"
]

(* The streaming "StreamingThoughts" box only holds a preview (of some thoughts, or the "Thinking" label), so it's
   written as "": *)
VerificationTest[
    Map[
        CellToString @ Cell[
            TextData @ { "Before\n", Cell[ BoxData @ TemplateBox[ { # }, "StreamingThoughts" ], "StreamingThoughts" ] },
            "ChatOutput"
        ] &,
        {
            "\"Some thoughts\"",
            DynamicBox @ ToBoxes[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingThinkingActive" ], StandardForm ]
        }
    ],
    { "Before", "Before" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Serialize-Streaming-Box"
]

(* Literal think tags are kept in the content of chat messages: *)
VerificationTest[
    thinkingState @ CellToChatMessage @ Cell[ TextData @ FormatMarkdown[ "<think>\nhmm\n</think>\nThe answer." ], "ChatOutput" ],
    <| "Role" -> "Assistant", "Content" -> "<think>\nhmm\n</think>\n\nThe answer." |>,
    SameTest -> MatchQ,
    TestID   -> "Thinking-Chat-Message-Literal"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Speech Input*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Parsing Rules*)

(* A <speech-input> element is passed as a whole (including its tags) to formatSpeechInput, which creates the
   "NotebookAssistantSpeechInput" box. formatSpeechInput is replaced by a stub here (see Definitions): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        thinkingFormat[ "Before\n<speech-input>\n<audio>not available</audio>\n<transcript>\nHello\n</transcript>\n</speech-input>\nAfter" ]
    ],
    {
        "Before\n",
        thinkingSpeechStub[ "<speech-input>\n<audio>not available</audio>\n<transcript>\nHello\n</transcript>\n</speech-input>" ],
        "\nAfter"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Element"
]

(* Each element is matched up to its own closing tag, and tags are matched case-insensitively: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        {
            thinkingFormat[ "<speech-input>A</speech-input> and <speech-input>B</speech-input>" ],
            thinkingFormat[ "<SPEECH-INPUT>A</Speech-Input>" ]
        }
    ],
    {
        { thinkingSpeechStub[ "<speech-input>A</speech-input>" ], " and ", thinkingSpeechStub[ "<speech-input>B</speech-input>" ] },
        { thinkingSpeechStub[ "<SPEECH-INPUT>A</Speech-Input>" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Multiple-And-Case"
]

(* The element comes before markdown in it, and it is recognized inside thoughts too: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        {
            thinkingFormat[ "<speech-input>```\nx\n```</speech-input>" ],
            thinkingThoughts[ "<think>a <speech-input>A</speech-input> b</think>" ]
        }
    ],
    {
        { thinkingSpeechStub[ "<speech-input>```\nx\n```</speech-input>" ] },
        TextData @ { "a ", thinkingSpeechStub[ "<speech-input>A</speech-input>" ], " b" }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Precedence"
]

(* While streaming, the element is formatted the same way: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        thinkingFormat[ "<speech-input>A</speech-input>", "Streaming" ]
    ],
    { thinkingSpeechStub[ "<speech-input>A</speech-input>" ] },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Streaming"
]

(* The element is recognized in text with markdown escapes too, with the same line breaks around it as without escapes: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        thinkingFormat[ "\\*x\\*\n<speech-input>A</speech-input>\nDone" ]
    ],
    { "*x*\n", thinkingSpeechStub[ "<speech-input>A</speech-input>" ], "\nDone" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Escaped"
]

(* An element without a closing tag or without content is plain text: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`formatSpeechInput = thinkingSpeechStub },
        thinkingFormat /@ { "<speech-input><transcript>Hi</transcript>", "<speech-input></speech-input>" }
    ],
    { { "<speech-input><transcript>Hi</transcript>" }, { "<speech-input></speech-input>" } },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Plain-Text"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Parsing the Element*)

(* The transcript is the trimmed text of the first <transcript> element (case-sensitive), or "" if there is none: *)
VerificationTest[
    Wolfram`Chatbook`SpeechInput`Private`parseSpeechTranscript /@ {
        "<speech-input><transcript>\n Hi \n</transcript></speech-input>",
        "<speech-input></speech-input>",
        "<transcript>a</transcript><transcript>b</transcript>",
        "<TRANSCRIPT>x</TRANSCRIPT>"
    },
    { "Hi", "", "a", "" },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Parse-Transcript"
]

(* The audio is read from an expression URI in the <audio> element (the link that serializeSpeechInput writes, or the
   link in an AudioBox, which earlier versions wrote), or None: *)
VerificationTest[
    Module[ { uri },
        uri = MakeExpressionURI[ "audio", "Recorded Speech Input", Audio[ ConstantArray[ 0., 800 ], SampleRate -> 8000 ] ];
        Wolfram`Chatbook`SpeechInput`Private`parseAudio /@ {
            "<audio>\\!\\(\\*AudioBox[\"" <> uri <> "\"]\\)</audio>",
            "<audio>" <> uri <> "</audio>",
            "<audio>not available</audio>",
            "<speech-input><transcript>Hi</transcript></speech-input>"
        }
    ],
    { _Audio, _Audio, None, None },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Parse-Audio"
]

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Serialization*)

(* The "NotebookAssistantSpeechInput" box serializes to a <speech-input> element. Without audio, the audio element
   says it's not available, and an empty transcript gives nothing: *)
VerificationTest[
    CellToString @ Cell[
        TextData @ {
            Cell[
                BoxData @ TemplateBox[ <| "Audio" -> None, "Transcript" -> "Hello there" |>, "NotebookAssistantSpeechInput" ],
                "NotebookAssistantSpeechInput",
                Background -> None
            ],
            "\nAnswer"
        },
        "ChatOutput"
    ],
    "<speech-input>\n<audio>not available</audio>\n<transcript>\nHello there\n</transcript>\n</speech-input>\n\nAnswer",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Serialize-No-Audio"
]

VerificationTest[
    CellToString @ Cell[
        TextData @ {
            Cell[
                BoxData @ TemplateBox[ <| "Audio" -> None, "Transcript" -> "  " |>, "NotebookAssistantSpeechInput" ],
                "NotebookAssistantSpeechInput",
                Background -> None
            ],
            "\nAnswer"
        },
        "ChatOutput"
    ],
    "Answer",
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Serialize-Empty-Transcript"
]

(* With audio, the audio is stored as an attachment and the element has its link, which gives the audio back. Chats
   get the link itself, and public CellToString output has it in an AudioBox, as for other audio: *)
VerificationTest[
    Module[ { audio, cell, chat, public },
        audio = Audio[ ConstantArray[ 0., 800 ], SampleRate -> 8000 ];
        cell = Cell[
            TextData @ {
                Cell[
                    BoxData @ TemplateBox[
                        <| "Audio" -> audio, "Transcript" -> "Hello" |>,
                        "NotebookAssistantSpeechInput"
                    ],
                    "NotebookAssistantSpeechInput",
                    Background -> None
                ]
            },
            "ChatOutput"
        ];
        chat = Block[ { Wolfram`Chatbook`Common`$uriBoxWrappers = False }, CellToString @ cell ];
        public = CellToString @ cell;
        {
            chat,
            public,
            Wolfram`Chatbook`SpeechInput`Private`parseAudio @ chat === audio,
            Wolfram`Chatbook`SpeechInput`Private`parseAudio @ public === audio
        }
    ],
    {
        s_String /; StringMatchQ[
            s,
            "<speech-input>\n<audio>![Recorded Speech Input](audio://content-" ~~ WordCharacter.. ~~
                ")</audio>\n<transcript>\nHello\n</transcript>\n</speech-input>"
        ],
        (* StringMatchQ would read \* as an escaped wildcard: *)
        t_String /; StringReplace[ t, "audio://content-" ~~ WordCharacter.. -> "audio://key" ] ===
            "<speech-input>\n<audio>\\!\\(\\*AudioBox[\"![Recorded Speech Input](audio://key)\"]\\)</audio>\n" <>
                "<transcript>\nHello\n</transcript>\n</speech-input>",
        True,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Speech-Serialize-Audio"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tags With No Content*)

(* A closed literal tag with nothing inside shows only the label, like one with only whitespace inside (see
   Thinking-Empty-Whitespace): *)
VerificationTest[
    {
        thinkingFormat /@ { "<think></think>\nAnswer", "<thinking></thinking>\nAnswer", "<think></think>" },
        thinkingFormat[ "<think></think>\nAnswer", "Streaming" ],
        thinkingRoundTrip[ "<think></think>\nAnswer" ]
    },
    {
        {
            { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ], "\n\nAnswer" },
            { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ], "\n\nAnswer" },
            { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] }
        },
        { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ], "\n\nAnswer" },
        "<think>\n\n</think>\n\nAnswer"
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Empty-No-Content"
]

(* While streaming, a complete opening tag with nothing after it yet shows the "Thinking" preview, as it does after
   a line break (see Thinking-Unterminated-Just-Opened). When finished, it's shown like a closed tag with nothing
   inside: *)
VerificationTest[
    {
        thinkingFormat[ #, "Streaming" ] & /@ { "<think>", "<thinking>", "Text <think>" },
        thinkingFormat /@ { "<think>", "<thinking>", "Text <think>" },
        thinkingRoundTrip /@ { "<think>", "Text <think>" }
    },
    {
        {
            { thinkingOpenerCell @ $thinkingActiveLabel },
            { thinkingOpenerCell @ $thinkingActiveLabel },
            { "Text ", thinkingOpenerCell @ $thinkingActiveLabel }
        },
        {
            { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] },
            { thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] },
            { "Text ", thinkingEmptyCell[ $thinkingFallbackLabel, $thinkingLiteralMeta ] }
        },
        { "<think>\n\n</think>", "Text <think>\n\n</think>" }
    },
    SameTest -> MatchQ,
    TestID   -> "Thinking-Unterminated-Opening-Tag-Only"
]

(* :!CodeAnalysis::EndBlock:: *)
