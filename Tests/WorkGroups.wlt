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

(* Formatting reads $ChatHandlerData (e.g. the tool method). Chats leave it set globally, so it can be left over from
   other test files that ran in the same kernel: *)
VerificationTest[
    Wolfram`Chatbook`$ChatHandlerData = <| |>,
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "ResetChatHandlerData"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Runs of tool calls, thoughts and discarded material at the top level of a chat output are folded into "ChatWorkGroup"
   cells (see Formatting/WorkGroups.wl). These tests check the grouping, the times in the headers, that the groups give
   the same string to the model (CellToString) and the same exploded cells, that saved chats keep the times, the helpers
   that the streaming code uses (see "Work Groups" in SendChat.wl), and the templates in the built stylesheet.

   Thought labels depend on the global timers $thinkingStart/$thinkingEnd, and streaming output is cached by source text,
   so every format runs in wgState with fresh copies of that state. Every tool call has its own ENDRESULT id. *)
VerificationTest[
    wgState // Attributes = { HoldFirst };
    wgState[ eval_ ] := Block[
        {
            Wolfram`Chatbook`$ChatHandlerData        = <| |>,
            Wolfram`Chatbook`Common`$thinkingStart   = None,
            Wolfram`Chatbook`Common`$thinkingEnd     = None,
            Wolfram`Chatbook`Common`$resultCellCache = <| |>
        },
        eval
    ];

    (* A finished tool call as it appears in a response, after Chatbook appended the result: *)
    wgToolCall[ id_String ] := StringJoin[
        "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\n",
        "RESULT\nok\nENDRESULT(", id, ")"
    ];

    (* A tool call and a reasoning summary as the service tool method and the Responses API write them: the tool call
       starts with a line break (toolRequestToString in LLMUtilities.wl) and its result ends with two (appendToolResult
       in SendChat.wl), and the summary ends with one (see Reasoning.wl): *)
    wgServiceToolCall[ id_String ] := "\n" <> wgToolCall[ id ] <> "\n\n";
    wgSummary[ id_String, text_String ] := "<think type='summary' id='" <> id <> "'>\n" <> text <> "\n</think>\n";

    (* The items of formatted output with work groups, without them, and in groups (see Tests/Common.wl): *)
    wgGrouped[ md_String ] := wgState @ FormatMarkdownGrouped @ md;
    wgUngrouped[ md_String ] := wgState @ Block[ { Wolfram`Chatbook`Common`$workGroups = False }, FormatMarkdownGrouped @ md ];

    (* The items with group cells replaced by { "Group", seconds, styles of the content items } and other cells by
       their styles: *)
    wgShape[ items_List ] := Replace[
        items,
        {
            group: Cell[ _, "ChatWorkGroup", ___ ] :> {
                "Group",
                FirstCase[ group, TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s, Missing[ ], Infinity ],
                Replace[ WorkGroupItems @ group, Cell[ _, style_String, ___ ] :> style, { 1 } ]
            },
            Cell[ _, style_String, ___ ] :> style
        },
        { 1 }
    ];

    wgString[ items_List ] := CellToString @ Cell[ TextData @ items, "ChatOutput" ];

    (* Responses with work, used to check that groups keep everything as it is without them: *)
    $wgCorpus = {
        "Intro.\n\n<think>\n**Plan**\nSome reasoning.\n</think>\n\n" <> wgToolCall[ "wg0001" ] <> "\n\nThe answer is **bold**.",
        "<think>a</think>\nDone.",
        "First.\n\n<think>x</think>\n\nMiddle text.\n\n" <> wgToolCall[ "wg0002" ] <> "\n\nLast.",
        "Cost \\$5.\n\n<think>\ncheck \\*this\\*\n</think>\n\nTotal \\*not bold\\* and &amp; done.",
        "A\r\n\r\n<think>\r\nx\r\n</think>\r\n\r\n" <> wgToolCall[ "wg0003" ] <> "\r\n\r\nB",
        "Text\n/wl\n1+1\n/exec\nRESULT\nOut[1]= 2\nENDRESULT(wg0004)\nAfter",
        wgToolCall[ "wg0005" ] <> "\nBad.\n/retry\n" <> wgToolCall[ "wg0006" ] <> "\nDone.",
        "Text before.\n\n<think>\nstill thinking when the chat was stopped",
        "Answer first.\n\n" <> wgToolCall[ "wg0007" ],
        "```wl\n1+1\n```\n\n<think>y</think>\n\n| a | b |\n|---|---|\n| 1 | 2 |",
        "<think></think>\nX",
        "- item one\n- item two\n\n<think>\n# Heading\nmore\n</think>\n## Section\nText.",
        "Intro." <> wgServiceToolCall[ "wg0008" ] <> wgSummary[ "rs0001", "Check." ] <> wgServiceToolCall[ "wg0009" ] <>
            wgServiceToolCall[ "wg0010" ] <> wgSummary[ "rs0002", "Done." ] <> "The answer.",
        wgSummary[ "rs0003", "Plan." ] <> wgServiceToolCall[ "wg0011" ] <> wgServiceToolCall[ "wg0012" ] <> "The answer."
    };
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "WorkGroups-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Grouping*)

(* A thought, a tool call and discarded material with only whitespace between them are one group: *)
VerificationTest[
    wgShape @ wgGrouped[
        "Intro.\n\n<think>x</think>\n\n" <> wgToolCall[ "wg0101" ] <> "\nBad.\n/retry\n" <> wgToolCall[ "wg0102" ] <> "\n\nAnswer."
    ],
    { "Intro. \n", { "Group", None, { "ThoughtsOpener", "\n", "DiscardedMaterial", "\n", "InlineToolCall" } }, "\nAnswer." },
    SameTest -> MatchQ,
    TestID   -> "Grouping-One-Run"
]

(* The blocks of a group are one line break apart, however much whitespace the response has between them (GH#2045). A
   thought still comes with a line break of its own, so the text after a group that ends with a thought starts after a
   blank line, also when it's a list. Without that blank line, the 16.0 front end crashed in testing while a list after
   such a group streamed in place before a later group (GH#2077). The corpus has the first two responses, so they're the
   same without groups (see Grouping-Keeps-Items): *)
VerificationTest[
    wgShape @ wgGrouped @ # & /@ {
        "Intro." <> wgServiceToolCall[ "wg0106" ] <> wgSummary[ "rs0101", "Check." ] <> wgServiceToolCall[ "wg0107" ] <>
            wgServiceToolCall[ "wg0108" ] <> wgSummary[ "rs0102", "Done." ] <> "The answer.",
        wgSummary[ "rs0103", "Plan." ] <> wgServiceToolCall[ "wg0109" ] <> wgServiceToolCall[ "wg0110" ] <> "The answer.",
        wgSummary[ "rs0104", "Plan." ] <> "- The answer."
    },
    {
        {
            "Intro. \n",
            {
                "Group",
                None,
                { "InlineToolCall", "\n", "ThoughtsOpener", "\n", "InlineToolCall", "\n", "InlineToolCall", "\n", "ThoughtsOpener" }
            },
            "\n\nThe answer."
        },
        { { "Group", None, { "ThoughtsOpener", "\n", "InlineToolCall", "\n", "InlineToolCall" } }, "\nThe answer." },
        { { "Group", None, { "ThoughtsOpener" } }, "\n\n", "InlineItem" }
    },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Block-Spacing-GH#2045"
]

(* Visible text between blocks ends a run, so there are two groups: *)
VerificationTest[
    wgShape @ wgGrouped[ "<think>a</think>\n\nAn update.\n\n" <> wgToolCall[ "wg0103" ] <> "\n\nDone." ],
    { { "Group", None, { "ThoughtsOpener" } }, "\n\nAn update. \n", { "Group", None, { "InlineToolCall" } }, "\nDone." },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Text-Ends-Run"
]

(* A run of one block is grouped too, and text without blocks has no group: *)
VerificationTest[
    {
        wgShape @ wgGrouped[ "Before.\n\n" <> wgToolCall[ "wg0104" ] <> "\n\nAfter." ],
        wgShape @ wgGrouped[ "Just **text**, with `code`.\n\n```wl\n1 + 1\n```" ]
    },
    {
        { "Before. \n", { "Group", None, { "InlineToolCall" } }, "\nAfter." },
        { Except[ { "Group", ___ } ].. }
    },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Single-Block-And-No-Blocks"
]

(* Whitespace after the last block of a run is after the group, so the content ends with a block: *)
VerificationTest[
    With[ { items = wgGrouped[ "<think>a</think>\n\n<think>b</think>\n\n\nAfter." ] },
        {
            Last @ WorkGroupItems @ First @ Cases[ items, Cell[ _, "ChatWorkGroup", ___ ] ],
            items[[ 2 ]]
        }
    ],
    { Cell[ _, "ThoughtsOpener", ___ ], _String? (StringStartsQ[ "\n" ]) },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Trailing-Whitespace-Outside"
]

(* The groups hold exactly the items that the output has without them: *)
VerificationTest[
    Select[ $wgCorpus, UnwrapWorkGroups @ wgGrouped[ # ] =!= wgUngrouped[ # ] & ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Keeps-Items"
]

VerificationTest[
    Select[ $wgCorpus, FreeQ[ wgGrouped @ #, Cell[ _, "ChatWorkGroup", ___ ] ] & ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Corpus-Has-Groups"
]

(* Only the top level is grouped, not the formatted contents of thoughts or tool results, and there are no groups while
   streaming or when they're turned off: *)
VerificationTest[
    Module[ { md },
        (* A tool result that has a thought (thoughts don't format tool calls or thoughts at all): *)
        md = "TOOLCALL: web_fetcher\n{\"url\":\"https://example.com\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\n<think>inner</think>\nok\nENDRESULT(wg0105)\n\nAnswer.";
        {
            Count[ wgGrouped @ md, Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
            Count[ wgState @ FormatMarkdownGrouped[ "Intro.\n\n<think>x</think>\n\nMore text.", "Streaming" ], Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
            Count[ wgUngrouped[ "Intro.\n\n<think>x</think>\n\nMore text." ], Cell[ _, "ChatWorkGroup", ___ ], Infinity ]
        }
    ],
    { 1, 0, 0 },
    SameTest -> MatchQ,
    TestID   -> "Grouping-Top-Level-Only"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Durations*)

(* Each group gets the time of its index in $workGroupDurations, rounded to at least a second, or None (the header then
   says "Worked"). The times are only used if there's one for each group: *)
VerificationTest[
    Function[
        durations,
        Block[ { Wolfram`Chatbook`Common`$workGroupDurations = durations },
            Cases[
                wgGrouped[ "<think>a</think>\n\nOne.\n\n<think>b</think>\n\nTwo.\n\n<think>c</think>\n\nThree.\n\n<think>d</think>\n\nFour." ],
                TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s,
                Infinity
            ]
        ]
    ] /@ { { 443.4, None, "x", 0.3 }, { 443.4, 2, 3 } },
    { { 443, None, None, 1 }, { None, None, None, None } },
    SameTest -> MatchQ,
    TestID   -> "Durations-By-Index"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroupDurations = { 7, 83 } },
        Wolfram`Chatbook`Common`workGroupDurations @ TextData @ wgGrouped[ "<think>a</think>\n\nOne.\n\n<think>b</think>\n\nTwo." ]
    ],
    { 7, 83 },
    SameTest -> MatchQ,
    TestID   -> "Durations-Extracted"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Serialization*)

(* The model gets the same string with and without groups: *)
VerificationTest[
    Select[ $wgCorpus, wgString @ wgGrouped[ # ] =!= wgString @ wgUngrouped[ # ] & ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Serialization-Same-String"
]

VerificationTest[
    Select[
        $wgCorpus,
        Function[
            md,
            CellToString[ Cell[ TextData @ wgGrouped @ md, "ChatOutput" ], "MaxCellStringLength" -> 40 ] =!=
                CellToString[ Cell[ TextData @ wgUngrouped @ md, "ChatOutput" ], "MaxCellStringLength" -> 40 ]
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Serialization-Same-String-Truncated"
]

(* In the sidebar, the output is in a message box template: *)
VerificationTest[
    Select[
        $wgCorpus,
        Function[
            md,
            With[
                {
                    sidebar = Function[
                        items,
                        Cell[
                            BoxData @ TemplateBox[
                                { Cell[ TextData @ items, Background -> None, Selectable -> True, Editable -> True ] },
                                "NotebookAssistant`Sidebar`AssistantMessageBox"
                            ],
                            "NotebookAssistant`Sidebar`ChatOutput"
                        ]
                    ]
                },
                CellToString @ sidebar @ wgGrouped @ md =!= CellToString @ sidebar @ wgUngrouped @ md
            ]
        ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Serialization-Same-String-Sidebar"
]

(* A group in progress that was left in a chat notebook's output (e.g. after the kernel quit while the response streamed)
   gives the string of its blocks, without its inner tail. The sidebar and the assistant window delete such an output: *)
VerificationTest[
    Module[ { items, tail, header },
        items  = WorkGroupItems @ First @ Cases[ wgGrouped[ "<think>a</think>\n\n" <> wgToolCall[ "wg0201" ] <> "\n\nB." ], Cell[ _, "ChatWorkGroup", ___ ] ];
        tail   = Cell[ BoxData @ FormBox[ DynamicModuleBox[ { Typeset`x$$ = 1 }, DynamicBox[ ToBoxes[ Typeset`x$$, StandardForm ] ], BoxID -> "wg-tail" ], TextForm ], ShowStringCharacters -> False ];
        header = TemplateBox[ { 1.*^9, "\"x\"" }, "ChatWorkGroupActiveHeader", BoxID -> "wg-header" ];
        {
            CellToString @ Cell[
                TextData @ { Wolfram`Chatbook`Common`workGroupCell[ header, Cell[ TextData @ Append[ items, tail ], "ChatWorkGroupContent" ] ] },
                "ChatOutput"
            ],
            CellToString @ Cell[ TextData @ items, "ChatOutput" ]
        }
    ],
    { s_String, s_String } /; StringContainsQ[ s, "<think>" ] && StringContainsQ[ s, "TOOLCALL: web_fetcher" ],
    SameTest -> MatchQ,
    TestID   -> "Serialization-Active-Group"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Explode*)

(* Exploding a grouped output gives the same cells as without groups: *)
VerificationTest[
    Select[
        $wgCorpus,
        ExplodeCell @ Cell[ TextData @ wgGrouped @ #, "ChatOutput" ] =!= ExplodeCell @ Cell[ TextData @ wgUngrouped @ #, "ChatOutput" ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "Explode-Same-Cells"
]

VerificationTest[
    FreeQ[ ExplodeCell @ Cell[ TextData @ wgGrouped @ First @ $wgCorpus, "ChatOutput" ], "ChatWorkGroup" | "ChatWorkGroupContent" ],
    True,
    SameTest -> MatchQ,
    TestID   -> "Explode-No-Group-Cells"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Saved Chats*)

(* An output cell's times are in its tagging rules (see makeReformattedCellTaggingRules), and its message keeps them,
   so that a saved chat shows them when it's restored. A cell without them gives a plain message: *)
VerificationTest[
    {
        CellToChatMessage[
            Cell[ "Worked on it.", "ChatOutput", TaggingRules -> <| "WorkDurations" -> { 12 } |> ],
            <| "HistoryPosition" -> 1 |>
        ],
        CellToChatMessage[ Cell[ "Worked on it.", "ChatOutput", TaggingRules -> <| "CellToStringData" -> "x" |> ], <| "HistoryPosition" -> 1 |> ],
        CellToChatMessage[ Cell[ "Worked on it.", "ChatOutput" ], <| "HistoryPosition" -> 1 |> ]
    },
    {
        KeyValuePattern @ { "Role" -> "Assistant", "Content" -> "Worked on it.", "WorkDurations" -> { 12 } },
        _Association? (! KeyExistsQ[ #, "WorkDurations" ] &),
        _Association? (! KeyExistsQ[ #, "WorkDurations" ] &)
    },
    SameTest -> MatchQ,
    TestID   -> "SavedChats-Message-Keeps-Durations"
]

(* The times are only for restoring chats, so they're not sent to the model: *)
VerificationTest[
    Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM[
        <| "ToolMethod" -> Automatic, "Model" -> <| "Service" -> "OpenAI", "Name" -> "gpt-4o" |> |>,
        {
            <| "Role" -> "User", "Content" -> "Hi" |>,
            <| "Role" -> "Assistant", "Content" -> "Hello", "WorkDurations" -> { 12 } |>
        }
    ],
    { KeyValuePattern[ "Role" -> "User" ], _Association? (FreeQ[ #, "WorkDurations" ] &) },
    SameTest -> MatchQ,
    TestID   -> "SavedChats-Not-Sent-To-Model"
]

(* A restored assistant message gets its times, and keeps them for saving the chat again: *)
VerificationTest[
    wgState @ ChatMessageToCell @ <|
        "Role"          -> "Assistant",
        "Content"       -> "Intro.\n\n<think>x</think>\n\nDone.",
        "WorkDurations" -> { 12 }
    |>,
    Cell[
        _TextData? (! FreeQ[ #, TemplateBox[ { 12 }, "ChatWorkGroupHeader", ___ ] ] &),
        "ChatOutput",
        ___,
        TaggingRules -> KeyValuePattern[ "WorkDurations" -> { 12 } ],
        ___
    ],
    SameTest -> MatchQ,
    TestID   -> "SavedChats-Restored-Durations"
]

(* Chats are saved as a ChatObject's messages (see EvaluateChatInput), which have the times in their "Metadata": *)
VerificationTest[
    Module[ { saved },
        saved = Last @ Wolfram`Chatbook`Actions`Private`constructChatObject[ {
            <| "Role" -> "User", "Content" -> "Hi" |>,
            <| "Role" -> "Assistant", "Content" -> "Intro.\n\n<think>x</think>\n\nDone.", "WorkDurations" -> { 12.4 } |>
        } ][ "Messages" ];
        {
            saved,
            wgState @ Cases[ ChatMessageToCell @ saved, TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s, Infinity ]
        }
    ],
    { KeyValuePattern[ "Metadata" -> KeyValuePattern[ "WorkDurations" -> { 12.4 } ] ], { 12 } },
    SameTest -> MatchQ,
    TestID   -> "SavedChats-Restored-From-ChatObject"
]

(* Toggling the formatting off and on again keeps the times from the cell's tagging rules: *)
VerificationTest[
    wgState @ Module[ { cell, on, off, onAgain },
        cell    = Cell[ "Intro.\n\n<think>x</think>\n\nDone.", "ChatOutput", TaggingRules -> <| "WorkDurations" -> { 12 } |> ];
        on      = Wolfram`Chatbook`Actions`Private`toggleFormatting0 @ cell;
        off     = Wolfram`Chatbook`Actions`Private`toggleFormatting0 @ on;
        onAgain = Wolfram`Chatbook`Actions`Private`toggleFormatting0 @ off;
        Cases[ #, TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s, Infinity ] & /@ { on, onAgain }
    ],
    { { 12 }, { 12 } },
    SameTest -> MatchQ,
    TestID   -> "SavedChats-Toggle-Formatting"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming Helpers*)

(* The tokens of text, as the formatter splits it: *)
VerificationTest[
    wgTokens[ md_String ] := wgState @ DeleteCases[
        StringSplit[ md, Wolfram`Chatbook`Formatting`Private`$textDataFormatRules, IgnoreCase -> True ],
        ""
    ];
    $wgStreamText = "\n<think>\n**Plan**\nx\n</think>\n\n" <> wgToolCall[ "wg0301" ] <> "\n\nText after.";
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-Definitions"
]

(* While a group is in progress, the main tail leaves out the blocks at the start (with the whitespace before and
   between them) and gives the label of the last one, and the group's inner tail shows only them: *)
VerificationTest[
    wgState @ Block[ { Wolfram`Chatbook`Common`$workGroupLabel = None },
        {
            Wolfram`Chatbook`Formatting`Private`groupWorkTokens[ wgTokens @ $wgStreamText, "SkipLeading" ],
            Wolfram`Chatbook`Common`$workGroupLabel,
            Head /@ Wolfram`Chatbook`Formatting`Private`groupWorkTokens[ wgTokens @ $wgStreamText, "OnlyLeading" ]
        }
    ],
    {
        { "\n\nText after." },
        { "ToolIconCallWebFetcher", _ },
        { String, Wolfram`Chatbook`Formatting`Private`thoughtsOpener, String, Wolfram`Chatbook`Formatting`Private`inlineToolCallCell }
    },
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-Leading-Work"
]

(* Text that doesn't start with a block has no leading work, and the label isn't changed: *)
VerificationTest[
    wgState @ Block[ { Wolfram`Chatbook`Common`$workGroupLabel = None },
        {
            Wolfram`Chatbook`Formatting`Private`groupWorkTokens[ wgTokens[ "Text first.\n\n<think>x</think>" ], "SkipLeading" ] ===
                wgTokens[ "Text first.\n\n<think>x</think>" ],
            Wolfram`Chatbook`Common`$workGroupLabel,
            Wolfram`Chatbook`Formatting`Private`groupWorkTokens[ wgTokens[ "Text first.\n\n<think>x</think>" ], "OnlyLeading" ]
        }
    ],
    { True, None, { } },
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-No-Leading-Work"
]

(* The position of the first block in the text that hasn't been written. A tool call in a code fence starts after the
   fence, which stays before the group, as it does before a pending tool call: *)
VerificationTest[
    wgState @ {
        Wolfram`Chatbook`Common`workRunStart[ "Hello\n<think>\nx" ],
        Wolfram`Chatbook`Common`workRunStart[ "No work here." ],
        Wolfram`Chatbook`Common`workRunStart[ "Intro\n```\n" <> wgToolCall[ "wg0302" ] <> "\n```" ],
        Wolfram`Chatbook`Common`workRunStart[ "<think>right away" ]
    },
    { 7, None, 11, 1 },
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-Work-Run-Start"
]

(* A run has ended once the text after it has visible text that can't be the start of another block. A line with a slash
   and a word could be a tool call, since the chunk handlers don't know the tools' names: *)
VerificationTest[
    wgState @ AssociationMap[
        Wolfram`Chatbook`Common`workRunEndedQ,
        {
            "", "  \n", "<thi", "\n\n<think type='summary'", "TOOL", "toolcall: x", "/wl", "/retry\n", "```\nTOOLCALL:",
            "```\n", "The answer", "```wl\nx = 1", "/notatool\nmore", "/not a tool\nmore", StringRepeat[ " ", 500 ] <> "text",
            StringRepeat[ "a", 400 ]
        }
    ],
    <|
        "" -> False, "  \n" -> False, "<thi" -> False, "\n\n<think type='summary'" -> False, "TOOL" -> False,
        "toolcall: x" -> False, "/wl" -> False, "/retry\n" -> False, "```\nTOOLCALL:" -> False, "```\n" -> False,
        "The answer" -> True, "```wl\nx = 1" -> True, "/notatool\nmore" -> False, "/not a tool\nmore" -> True,
        StringRepeat[ " ", 500 ] <> "text" -> False, StringRepeat[ "a", 400 ] -> True
    |>,
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-Work-Run-Ended"
]

VerificationTest[
    {
        Wolfram`Chatbook`Common`joinWorkGroupItems @ { "a", "\n", Cell[ "c" ], "\n", "\n", Cell[ "d" ] },
        Wolfram`Chatbook`Formatting`Private`splitTrailingWhitespace @ { Cell[ "c" ], "\n", Cell[ "d" ], "\n", " " },
        Wolfram`Chatbook`Formatting`Private`splitTrailingWhitespace @ { Cell[ "c" ] },
        Wolfram`Chatbook`Formatting`Private`splitTrailingWhitespace @ { "\n" }
    },
    {
        { "a\n", Cell[ "c" ], "\n\n", Cell[ "d" ] },
        { { Cell[ "c" ], "\n", Cell[ "d" ] }, { "\n", " " } },
        { { Cell[ "c" ] }, { } },
        { { }, { "\n" } }
    },
    SameTest -> MatchQ,
    TestID   -> "StreamingHelpers-Items"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Labels*)

(* The header of a group in progress shows the latest heading of streaming thoughts, the first line of finished ones,
   or the tool call's label in its state. Empty thoughts use the localized fallback: *)
VerificationTest[
    wgState @ Map[
        Wolfram`Chatbook`Formatting`Private`workTokenLabel,
        {
            Wolfram`Chatbook`Formatting`Private`thinkingOpener[ "**First**\nx" ],
            Wolfram`Chatbook`Formatting`Private`thinkingOpener[ "**First**\nx\n**Second**\nmore" ],
            Wolfram`Chatbook`Formatting`Private`thinkingOpener[ "" ],
            Wolfram`Chatbook`Formatting`Private`thoughtsOpener[ "**Done**\nx" ],
            Wolfram`Chatbook`Formatting`Private`thoughtsOpener[ "" ],
            Wolfram`Chatbook`Formatting`Private`inlineToolCallCell[ wgToolCall[ "wg0401" ] ],
            Wolfram`Chatbook`Formatting`Private`inlineToolCallCell[ "TOOLCALL: web_fetcher\n{\"url\":\"x\"}" ]
        }
    ],
    {
        { "ThoughtsIcon", "First" },
        { "ThoughtsIcon", "Second" },
        { "ThoughtsIcon", Dynamic[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingThinkingActive" ] ] },
        { "ThoughtsIcon", "Done" },
        { "ThoughtsIcon", Dynamic[ FEPrivate`FrontEndResource[ "ChatbookStrings", "FormattingThinkingCompleteFallback" ] ] },
        { "ToolIconCallWebFetcher", _? (! FreeQ[ #, "FormattingToolLabelDoneWebFetcher" ] &) },
        { "ToolIconCallWebFetcher", _? (! FreeQ[ #, "FormattingToolLabelActiveWebFetcher" ] &) }
    },
    SameTest -> MatchQ,
    TestID   -> "Labels-Tokens"
]

(* Formatted blocks give the same kind of label, and other items give None: *)
VerificationTest[
    wgState @ Module[ { thought, tool, discarded },
        thought   = First @ Cases[ wgUngrouped[ "<think>\n**Done**\nx\n</think>\nA" ], Cell[ _, "ThoughtsOpener", ___ ] ];
        tool      = First @ Cases[ wgUngrouped[ wgToolCall[ "wg0402" ] ], Cell[ _, "InlineToolCall", ___ ] ];
        discarded = First @ Cases[ wgUngrouped[ wgToolCall[ "wg0403" ] <> "\nBad.\n/retry\n" <> wgToolCall[ "wg0404" ] ], Cell[ _, "DiscardedMaterial", ___ ] ];
        {
            Wolfram`Chatbook`Common`workCellLabel @ thought,
            Wolfram`Chatbook`Common`workCellLabel @ tool,
            Wolfram`Chatbook`Common`workCellLabel @ ReplaceAll[ tool, "ChatToolCall" -> "ChatToolCallPending" ],
            First @ Wolfram`Chatbook`Common`workCellLabel @ discarded,
            Wolfram`Chatbook`Common`workCellLabel @ "text",
            Wolfram`Chatbook`Common`workCellLabel @ Cell[ "x", "InlineCode" ]
        }
    ],
    {
        { "ThoughtsIcon", RawBoxes[ "\"Done\"" ] },
        { "ToolIconCallWebFetcher", _? (! FreeQ[ #, "FormattingToolLabelDoneWebFetcher" ] &) },
        { "ToolIconCallWebFetcher", _? (! FreeQ[ #, "FormattingToolLabelActiveWebFetcher" ] &) },
        None,
        None,
        None
    },
    SameTest -> MatchQ,
    TestID   -> "Labels-Cells"
]

(* A completed thought's preview, not its duration, is used in a live group header. *)
VerificationTest[
    Wolfram`Chatbook`Common`workCellLabel @ Cell[
        BoxData @ TemplateBox[ { TextData @ { "Reasoning" }, "duration", <| "Type" -> "Summary" |>, "preview" }, "ThoughtsOpener" ],
        "ThoughtsOpener"
    ],
    { "ThoughtsIcon", RawBoxes[ "preview" ] },
    SameTest -> MatchQ,
    TestID   -> "Labels-Thought-Preview"
]

(* The icon inherits the group header's color, including its hover and pressed states: *)
VerificationTest[
    {
        Wolfram`Chatbook`Common`workLabelBoxes @ { "ThoughtsIcon", "Plan" },
        Wolfram`Chatbook`Common`workLabelBoxes @ { None, "Plan" }
    },
    {
        RowBox @ {
            PaneBox[ DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ThoughtsIcon" ][ CurrentValue[ FontColor ] ], ___ ], ___ ],
            _String,
            "\"Plan\""
        },
        "\"Plan\""
    },
    SameTest -> MatchQ,
    TestID   -> "Labels-Boxes"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Templates*)

(* The header and Hide row templates, like the tool call and thoughts templates (see Thoughts-Templates-Like-Tool-Calls
   in Formatting.wlt), run in the front end (buttons with Evaluator -> None that return Null) or its "System" kernel (the
   texts and times), so they work while the main kernel is busy. The rows toggle the group cell's "WorkGroupOpen", since
   inline cells inherit tagging rules ("Open" would also open the thoughts in the group). The timer of a group in progress
   is updated every second, and no progress indicator is in a hidden default pane: *)
VerificationTest[
    $wgStyles = KeySort @ Association @ Cases[
        Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
        cell: Cell[ StyleData[ name: "ChatWorkGroupHeader" | "ChatWorkGroupActiveHeader" | "ChatWorkGroupHide" ], ___ ] :> name -> cell,
        Infinity
    ];
    {
        Keys @ $wgStyles,
        Union @ Cases[
            $wgStyles,
            ButtonBox[ ___, ButtonFunction :> f_, ___, Evaluator -> None, ___ ] :> MatchQ[ HoldComplete @ f, HoldComplete[ _; Null ] ],
            Infinity
        ],
        Union @ Cases[ $wgStyles, ButtonBox[ ___, Evaluator -> e_, ___ ] :> e, Infinity ],
        Union @ Cases[ $wgStyles, ( DynamicBox | Dynamic )[ _, opts___ ] :> Lookup[ { opts }, Evaluator, Automatic ], Infinity ],
        Union @ Cases[ $wgStyles, { TaggingRules, key_String } :> key, Infinity ],
        Cases[ $wgStyles[ "ChatWorkGroupActiveHeader" ], DynamicBox[ _, ___, UpdateInterval -> u_, ___ ] :> u, Infinity ],
        Lookup[ Map[ FreeQ[ #, UpdateInterval ] &, $wgStyles ], { "ChatWorkGroupHeader", "ChatWorkGroupHide" } ],
        Cases[ $wgStyles, PaneSelectorBox[ panes_List, _, default: Except[ _Rule ], ___ ] :> default, Infinity ]
    },
    {
        { "ChatWorkGroupActiveHeader", "ChatWorkGroupHeader", "ChatWorkGroupHide" },
        { True },
        { None },
        { OrderlessPatternSequence[ None, "System" ] },
        { "WorkGroupOpen" },
        { 1 },
        { True, True },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "Templates-Front-End-Only"
]

(* Follow one thought through the active header. A partial heading keeps the previous preview, and closing the tag
   switches back to the first line while the group is still active. *)
VerificationTest[
    wgState @ Block[ { Wolfram`Chatbook`Common`$workGroupLabel = None },
        Module[ { display, headerLabel },
            display = FirstCase[ $wgStyles[ "ChatWorkGroupActiveHeader" ], (DisplayFunction -> f_) :> f, Missing[ ], Infinity ];
            headerLabel[ text_ ] := (
                Wolfram`Chatbook`Formatting`Private`groupWorkTokens[ wgTokens @ text, "SkipLeading" ];
                FirstCase[
                    display[ 0, Wolfram`Chatbook`Common`workLabelBoxes @ Wolfram`Chatbook`Common`$workGroupLabel ],
                    RowBox[ { _PaneBox, _String, label_ } ] :> label,
                    Missing[ ], Infinity
                ]
            );
            headerLabel /@ {
                "<think>**Plan**\nDetails\n**Check",
                "<think>**Plan**\nDetails\n**Check**\nMore",
                "<think>**Plan**\nDetails\n**Check**\nMore</think>"
            }
        ]
    ],
    { "\"Plan\"", "\"Check\"", "\"Plan\"" },
    SameTest -> MatchQ,
    TestID   -> "Labels-Streaming-Thought-Header"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Open Groups*)

(* Groups that were opened while the response streamed stay open when the cell is rewritten. They have no ids, so they're
   matched by their order, which is only known to be the same if the number of groups is (a retried tool call merges two
   runs into one group, for example). Otherwise, the groups are left closed: *)
VerificationTest[
    Module[ { new, old, fewer, openStates },
        new   = Cell[ TextData @ wgGrouped[ "<think>a</think>\n\nOne.\n\n<think>b</think>\n\nTwo.\n\n<think>c</think>\n\nThree." ], "ChatOutput" ];
        fewer = Cell[ TextData @ wgGrouped[ "<think>a</think>\n\nOne.\n\n<think>b</think>\n\nTwo." ], "ChatOutput" ];
        old   = MapAt[
            Append[ #, TaggingRules -> <| "WorkGroupOpen" -> True |> ] &,
            new,
            Position[ new, Cell[ _, "ChatWorkGroup", ___ ] ][[ { 2 } ]]
        ];
        openStates = Cases[
            #,
            Cell[ _, "ChatWorkGroup", opts___ ] :> MatchQ[ { opts }, { ___, TaggingRules -> KeyValuePattern[ "WorkGroupOpen" -> True ], ___ } ],
            Infinity
        ] &;
        {
            openStates @ Wolfram`Chatbook`SendChat`Private`keepOpenWorkGroups[ new, old ],
            openStates @ Wolfram`Chatbook`SendChat`Private`keepOpenWorkGroups[ fewer, old ],
            Wolfram`Chatbook`SendChat`Private`keepOpenWorkGroups[ new, new ] === new
        }
    ],
    { { False, True, False }, { False, False }, True },
    SameTest -> MatchQ,
    TestID   -> "OpenGroups-Kept-By-Order"
]

(* :!CodeAnalysis::EndBlock:: *)
