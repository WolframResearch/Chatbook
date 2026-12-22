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

(* While streaming, writeChunk0 writes the finished parts of the dynamic content as static content (see streamingSplit
   in Formatting/StreamSplit.wl). The lexer reads each line once, keeping its state between chunks, and the formatter
   only checks a split point when the lexer proposes one. These tests check that the state gives the same results as
   starting over for every chunk, and that the formatter isn't run for chunks without a proposal. Tests/StreamingSplit.wlt
   checks that the static parts don't change the formatted response. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* Splits a string into chunks of random lengths: *)
    randomChunks[ text_String, seed_Integer, max_Integer ] := BlockRandom[
        SeedRandom @ seed;
        Module[ { sizes = { }, total = 0, k },
            While[ total < StringLength @ text,
                k = Min[ RandomInteger[ { 1, max } ], StringLength @ text - total ];
                AppendTo[ sizes, k ];
                total += k
            ];
            StringTake[ text, Transpose @ { Accumulate @ sizes - sizes + 1, Accumulate @ sizes } ]
        ]
    ];

    (* Changes made to the dynamic content outside of writeChunk0 (e.g. by checkForBadRetry, appendToolResult,
       trimPartialStopToken, appendCitations, and removeSeverityTag): *)
    modifyContent[ content_String ] := Switch[ RandomInteger[ { 1, 5 } ],
        1, content <> "\n/retry\n",
        2, content <> "\nRESULT\nOut[1]= 2\nENDRESULT(xyz)\n",
        3, StringDrop[ content, -Min[ StringLength @ content, RandomInteger[ { 1, 4 } ] ] ],
        4, content <> " [1](https://example.com/source) (citation)",
        5, StringDrop[ content, Min[ StringLength @ content, RandomInteger[ { 1, 30 } ] ] ]
    ];

    (* Updates the dynamic content for each chunk like writeChunk0 does, occasionally modifying it in between chunks,
       and compares the split with the split from a new state at every step. Gives the number of mismatches. The
       probability of modifying the content before each chunk is given by `p`: *)
    compareSplits[ chunks_List, seed_Integer, p_: 0.05 ] := BlockRandom[
        SeedRandom @ seed;
        Module[ { dynamic = ProgressIndicator[ ], state = None, mismatches = 0, new, split },
            Do[
                If[ StringQ @ dynamic && RandomReal[ ] < p, dynamic = modifyContent @ dynamic ];
                new   = Wolfram`Chatbook`SendChat`Private`appendStringContent[ dynamic, chunk ];
                split = Wolfram`Chatbook`Common`streamingSplit[ new, state ];
                If[ Most @ split =!= Most @ Wolfram`Chatbook`Common`streamingSplit[ new, None ], mismatches++ ];
                state   = Last @ split;
                dynamic = split[[ 2 ]],
                { chunk, chunks }
            ];
            mismatches
        ]
    ];

    (* Streams chunks through writeChunk0 with front end operations stubbed out, giving the parts that would be written
       as static content along with the final container contents: *)
    writeChunks[ chunks_List ] := Module[ { container, static = { } },
        container = <|
            "DynamicContent"   -> ProgressIndicator[ Appearance -> "Percolate" ],
            "FullContent"      -> ProgressIndicator[ Appearance -> "Percolate" ],
            "DynamicBoxObject" -> BoxObject[ FrontEndObject[ ], 1 ]
        |>;
        Block[
            {
                Wolfram`Chatbook`Common`$alwaysOpen                         = False,
                Wolfram`Chatbook`Common`$cloudNotebooks                     = False,
                Wolfram`Chatbook`SendChat`Private`$dynamicSplit             = True,
                Wolfram`Chatbook`SendChat`Private`writeDynamicChunkAsStatic = Function[ AppendTo[ static, #1 ] ],
                Wolfram`Chatbook`SendChat`Private`openChatCell              = Function[ Null ]
            },
            Scan[ Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, #, # ] &, chunks ]
        ];
        { static, container[ "DynamicContent" ], container[ "FullContent" ] }
    ];

    (* The number of formatter splits (see streamSplitPointQ) for streaming the chunks: *)
    countFormatterSplits[ chunks_List ] := Module[ { count = 0 },
        Internal`InheritedBlock[ { Wolfram`Chatbook`Formatting`Private`streamSplitPointQ },
            PrependTo[
                DownValues @ Wolfram`Chatbook`Formatting`Private`streamSplitPointQ,
                HoldPattern[ Wolfram`Chatbook`Formatting`Private`streamSplitPointQ[ args__ ] ] /; (count++; False) :> Null
            ];
            writeChunks @ chunks
        ];
        count
    ];

    (* Makes "wl" and "wa" valid tool names for simple tool calls: *)
    withToolNames // Attributes = { HoldFirst };
    withToolNames[ eval_ ] := Block[
        { Wolfram`Chatbook`Common`toolShortNameQ = Function[ MemberQ[ { "wl", "wa" }, #1 ] ] },
        eval
    ];

    $splitCorpora = <|
        "Markdown" -> StringJoin[
            "## Solving the problem\n\nTo compute the **eigenvalues** of a matrix (in general), use `Eigenvalues`.\n\n",
            "```wl\nm = {{2, -1}, {-1, 2}};\nEigenvalues[m]\n```\n\n",
            "Inline code like ```Eigenvalues[m]``` is not a block. Use `N[m]` (machine precision) for speed.\n\n",
            "```\nplain block without a language\n```\n",
            "| Function | Returns |\n|---|---|\n| `Eigenvalues` | values (exact) |\n\n",
            "````markdown\n```wl\nnested\n```\n````\n\nDone."
        ],
        "Images" -> StringJoin[
            "Here is a plot (see below):\n\n![Plot of sin(x)](attachment://content-1234.png)\n\n",
            "And another ![a [nested](link) alt](https://example.com/a.png) inline (with parens).\n\n",
            "![unterminated](https://example.com/b.png\n\nmore text (with parens) here.\n\n",
            "![second](https://example.com/c.png) and ![third](https://example.com/d.png)."
        ],
        "ToolCalls" -> StringJoin[
            "Let me check that (quickly).\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"Prime[5]\"}\n",
            "ENDARGUMENTS\nENDTOOLCALL\nRESULT\n11\nENDRESULT\n\nThe answer is 11 (the fifth prime).\n\n",
            "TOOLCALL: web_search\n{\"query\": \"x\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nfound (2)\nENDRESULT(a1b2c3)\n\n",
            "Done."
        ],
        "SimpleToolCalls" -> StringJoin[
            "Running it now:\n\n/wl\nPrime[123]\n/exec\nRESULT\nOut[1]= 677\nENDRESULT(70ua8j1ev)\n\n",
            "The result is 677 (as expected).\n\n```\n/wl\n1 + 1\n```\n\n",
            "```wl\n/wa\nweather\n```\n\nENDRESULT without a tool call, then ENDRESULT( and ENDRESULT(x) here.\n\n",
            "  /wa\npopulation of France\n/exec\nRESULT\n68 million\nENDRESULT\n"
        ],
        "Thinking" -> StringJoin[
            "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2 (as expected), see ![sum](attachment://a).\n",
            "</think>\nThe answer is:\n\n```wl\n1 + 1\n```\n\nIt gives 2, and ![a plot](attachment://content-1) shows it."
        ],
        (* Auto-correction can change text that came before the new chunk: *)
        "AutoCorrect" -> StringJoin[
            "Audio: \\!\\(\\*AudioBox[\"attachment://audio-1.wav\"]\\) done (ok).\n\n",
            "Some ```inline``` code and paclet:ref/ResourceFunction/Foo (a link).\n\n",
            "```wl\nx = 1\n```\nEnd."
        ],
        "Prose" -> StringRiffle[
            Table[
                "Paragraph " <> ToString @ i <> " talks about f(x) = x^2 (a parabola), with `code` and **bold** text.",
                { i, 40 }
            ],
            "\n\n"
        ]
    |>;
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*streamingSplit*)

(* A split point waits for enough text after it (a whole line, or 7 characters of it), since the next line can start a
   block that takes the newline. It's at the end of the line of a finished block or tool call result, so the rest starts
   with the newline, as in the whole response. There's no split before a tool call, since the text before it is written
   with the pending tool call: *)
VerificationTest[
    Most @ Wolfram`Chatbook`Common`streamingSplit[ #, None ] & /@ {
        "Some text",
        "Some text (more)\n```wl\n1+1",
        "Some text (more)\n```wl\n1+1\n```",
        "Some text (more)\n```wl\n1+1\n```\n\n",
        "Some text (more)\n```wl\n1+1\n```\nMore text",
        "```wl\n1+1\n```\nMore text",
        "See ![plot](attachment://content-abcde)\nMore text",
        "Text\nTOOLCALL: web_search\n{\"query\": \"x\"",
        "Text\nTOOLCALL: web_search\n{\"query\": \"x\"}\nENDTOOLCALL\nRESULT\nok\nENDRESULT(ab)\nMore text",
        "```wl\n1+1\n```\n* a",
        "```wl\r\n1+1\r\n```\r\nMore text",
        ""
    },
    {
        { None, "Some text" },
        { None, "Some text (more)\n```wl\n1+1" },
        { None, "Some text (more)\n```wl\n1+1\n```" },
        { None, "Some text (more)\n```wl\n1+1\n```\n\n" },
        { "Some text (more)\n```wl\n1+1\n```", "\nMore text" },
        { "```wl\n1+1\n```", "\nMore text" },
        { "See ![plot](attachment://content-abcde)", "\nMore text" },
        { None, "Text\nTOOLCALL: web_search\n{\"query\": \"x\"" },
        { "Text\nTOOLCALL: web_search\n{\"query\": \"x\"}\nENDTOOLCALL\nRESULT\nok\nENDRESULT(ab)", "\nMore text" },
        { None, "```wl\n1+1\n```\n* a" },
        { "```wl\r\n1+1\r\n```", "\r\nMore text" },
        { None, "" }
    },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-SplitPoints"
]

(* Nothing in a code block, think tag or tool call that's still open is split out of it: *)
VerificationTest[
    First @ Wolfram`Chatbook`Common`streamingSplit[ #, None ] & /@ {
        "TOOLCALL: create_notebook\n{\"content\": \"```wl\nx\n```\n\n![a](attachment://content-abcde)\nmore",
        "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2.",
        "````markdown\n```wl\nnested\n```\nmore",
        "* a bullet with ```wl code\nnot a block\nmore",
        "| a | ![b](attachment://content-bbbbb) |\n|---|---|"
    },
    { None, None, None, None, None },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-OpenBlocks"
]

(* A finished think tag is a split point: *)
VerificationTest[
    Most @ Wolfram`Chatbook`Common`streamingSplit[ #, None ] & /@ {
        "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2.\n</think>\nThe answer",
        "<think type='summary' id='abc123'>\n**Planning**\n</think>\nHere it is",
        "The opener:\n```xml\n<think>\n```\nDone.\n"
    },
    {
        { "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2.\n</think>", "\nThe answer" },
        { "<think type='summary' id='abc123'>\n**Planning**\n</think>", "\nHere it is" },
        { "The opener:\n```xml\n<think>\n```", "\nDone.\n" }
    },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-ThinkTags"
]

(* The state is not used after the start of the content changes (e.g. when removeSeverityTag removes a tag): *)
VerificationTest[
    Module[ { state },
        state = Last @ Wolfram`Chatbook`Common`streamingSplit[ "[WARNING] Here is code:\n```wl\nx\n``", None ];
        Most @ Wolfram`Chatbook`Common`streamingSplit[ "Here is code:\n```wl\nx\n```\nAnd then more", state ]
    ],
    { "Here is code:\n```wl\nx\n```", "\nAnd then more" },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-ChangedStart"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Streaming*)

(* Splits the content from random chunkings of each corpus, and compares the results with a new state at every step: *)
VerificationTest[
    Flatten[
        Table[
            With[
                {
                    result = If[ tools,
                        withToolNames @ compareSplits[ randomChunks[ corpus, seed, max ], seed ],
                        compareSplits[ randomChunks[ corpus, seed, max ], seed ]
                    ]
                },
                If[ result === 0, { }, { { corpus, seed, max, tools, result } } ]
            ],
            { corpus, Values @ $splitCorpora },
            { seed, 3 },
            { max, { 3, 9, 25 } },
            { tools, { False, True } }
        ],
        4
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-RandomChunks"
]

(* The formatter only checks the split points that the lexer proposes, so prose doesn't need any checks, and a response
   with blocks needs about one for each block: *)
VerificationTest[
    {
        countFormatterSplits @ randomChunks[ $splitCorpora[ "Prose" ], 1, 9 ],
        countFormatterSplits @ randomChunks[ "<think>\n```wl\n1+1\n```\n</think>\n" <> $splitCorpora[ "Prose" ], 1, 9 ],
        countFormatterSplits @ randomChunks[ $splitCorpora[ "Markdown" ], 1, 9 ]
    },
    { 0, 1, _? (LessEqualThan[ 6 ]) },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-FormatterChecks"
]

(* Static parts are actually written while streaming: *)
VerificationTest[
    Module[ { static, dynamic, full },
        { static, dynamic, full } = writeChunks @ randomChunks[ $splitCorpora[ "Markdown" ], 1, 5 ];
        {
            Length @ static >= 2,
            StringContainsQ[ StringJoin @ static, "```wl\nm = {{2, -1}, {-1, 2}};\nEigenvalues[m]\n```" ],
            StringContainsQ[ StringJoin @ static, "```\nplain block without a language\n```" ],
            StringEndsQ[ full, dynamic ]
        }
    ],
    { True, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "WriteChunk0-StaticParts"
]

(* The static parts that are written never end in the thoughts: *)
VerificationTest[
    Flatten @ Table[
        Module[ { static },
            static = First @ writeChunks @ randomChunks[ $splitCorpora[ "Thinking" ], seed, max ];
            {
                Length @ static >= 1,
                AllTrue[ static, StringCount[ #, "<think" ] === StringCount[ #, "</think" ] & ]
            }
        ],
        { seed, 3 },
        { max, { 3, 20 } }
    ],
    { True .. },
    SameTest -> MatchQ,
    TestID   -> "WriteChunk0-ThinkTags"
]

(* :!CodeAnalysis::EndBlock:: *)
