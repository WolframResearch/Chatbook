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

(* Formatting reads $ChatHandlerData (e.g. for the tool method and the short names of tools). Chats leave it set
   globally on purpose, so it can be left over from other test files that ran in the same kernel: *)
VerificationTest[
    Wolfram`Chatbook`$ChatHandlerData = <| |>,
    <| |>,
    SameTest -> MatchQ,
    TestID   -> "ResetChatHandlerData"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)

(* While a response streams, writeChunk0 writes the parts of the response that are finished as static content, and
   they're never formatted again. These tests stream whole responses through writeChunk0 in random chunks, and check
   that the static parts and the rest give the same formatted parts as the whole response, so that a part is never
   committed too early (for example, a code block from the arguments of a tool call that's still streaming). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* Splits a string into chunks of random lengths: *)
    ssChunks[ text_String, seed_Integer, max_Integer ] := BlockRandom[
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

    (* Streams chunks through writeChunk0 with front end operations stubbed out, giving the static parts and the final
       container: *)
    ssStream[ chunks_List ] := Module[ { container, static = { } },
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
            Scan[
                Function[
                    Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, #, # ];
                    (* Only the first part is written without the whitespace before it (see appendStringContent): *)
                    If[ static =!= { }, container[ "StaticWritten" ] = True ]
                ],
                chunks
            ]
        ];
        <| "Static" -> static, "Dynamic" -> container[ "DynamicContent" ], "Full" -> container[ "FullContent" ] |>
    ];

    (* Formats a part of the response as writeStaticChunkInPlace and finishChatOutputInPlace do: *)
    ssFormat[ text_String, trim_ ] := Block[
        {
            Wolfram`Chatbook`Common`$cloudNotebooks = False,
            Wolfram`Chatbook`SendChat`Private`$settings = $ssSettings
        },
        Wolfram`Chatbook`SendChat`Private`formatStaticChunk[ $ssSettings, text, trim ]
    ];

    (* The static parts that change the formatted response, as { static parts so far, expected, actual }. This is the
       exact check that finishChatOutputInPlace makes before it finishes the cell in place instead of rewriting it: *)
    ssInconsistent[ result_Association ] := Module[ { static, whole, split },
        static = result[ "Static" ];
        whole  = ssFormat[ StringTrim @ result[ "Full" ], True ];
        split  = Join[
            Flatten @ MapIndexed[ ssFormat[ #1, If[ First @ #2 === 1, Left, False ] ] &, static ],
            ssFormat[ result[ "Dynamic" ], If[ static === { }, True, Right ] ]
        ];
        If[ Wolfram`Chatbook`SendChat`Private`sameInPlaceItemsQ[ split, whole ], { }, { static, whole, split } ]
    ];

    $ssSettings = <|
        "AutoFormat"            -> True,
        "StreamingOutputMethod" -> Automatic,
        "ToolMethod"            -> Automatic,
        "ProcessingFunctions"   -> <| |>
    |>;

    (* Makes "wl", "wa" and "create_nb" valid tool names for simple tool calls: *)
    ssWithToolNames // Attributes = { HoldFirst };
    ssWithToolNames[ eval_ ] := Block[
        { Wolfram`Chatbook`Common`toolShortNameQ = Function[ MemberQ[ { "wl", "wa", "create_nb" }, #1 ] ] },
        eval
    ];

    $ssCorpora = <|
        "Markdown" -> StringJoin[
            "## Solving the problem\n\nTo compute the **eigenvalues** of a matrix (in general), use `Eigenvalues`.\n\n",
            "```wl\nm = {{2, -1}, {-1, 2}};\nEigenvalues[m]\n```\n\n",
            "Inline code like ``Eigenvalues[m]`` is not a block. Use `N[m]` (machine precision) for speed.\n\n",
            "```\nplain block without a language\n```\n",
            "| Function | Returns |\n|---|---|\n| `Eigenvalues` | values (exact) |\n\n",
            "````markdown\n```wl\nnested\n```\n````\n\nDone."
        ],
        "Images" -> StringJoin[
            "Here is a plot (see below):\n\n![Plot of sin(x)](attachment://content-1234.png)\n\n",
            "And another ![a [nested](link) alt](https://example.com/a.png) inline (with parens).\n\n",
            "![second](https://example.com/c.png) and ![third](https://example.com/d.png)."
        ],
        "ToolCalls" -> StringJoin[
            "Let me check that (quickly).\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"Prime[5]\"}\n",
            "ENDARGUMENTS\nENDTOOLCALL\nRESULT\n11\nENDRESULT\n\nThe answer is 11 (the fifth prime).\n\n",
            "TOOLCALL: web_search\n{\"query\": \"x\"}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nfound (2)\nENDRESULT(a1b2c3)\n\n",
            "Done."
        ],
        (* Markdown in the arguments of a tool call (the bug that this guards against): *)
        "ToolCallArguments" -> StringJoin[
            "I'll create the notebook.\n\nTOOLCALL: create_notebook\n{\n\"content\": \"# Plots\n\n",
            "```wl\nPlot[Sin[x], {x, 0, 10}]\n```\n\n![a plot](attachment://content-ab12c)\n\n```wl\n1 + 1\n```\"\n}\n",
            "ENDARGUMENTS\nENDTOOLCALL\nRESULT\nCreated.\nENDRESULT(9f8e7d)\n\nThe notebook is ready:\n\n",
            "```wl\nNotebookOpen[nb]\n```\n\nThe notebook is open."
        ],
        "SimpleToolCallArguments" -> StringJoin[
            "Here it is:\n\n/create_nb\n# Plots\n\n```wl\nPlot[x, {x, 0, 1}]\n```\n\n![plot](attachment://content-x1y2z)\n",
            "/exec\nRESULT\nCreated.\nENDRESULT(70ua8j1ev)\n\n```wl\nx = 1\n```\nDone."
        ],
        "Thinking" -> StringJoin[
            "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2 (as expected), see ![sum](attachment://a).\n",
            "</think>\nThe answer is:\n\n```wl\n1 + 1\n```\n\nIt gives 2, and ![a plot](attachment://content-1) shows it."
        ],
        "Reasoning" -> StringJoin[
            "<think type='summary' id='abc123'>\n**Planning**\n\nI will write ```code``` and call (maybe) a tool.\n",
            "</think>\nHere is the code:\n\n```wl\nf[x_] := x^2\n```\n\nAnd f(3) = 9."
        ],
        "Blocks" -> StringJoin[
            "<thinking>\nThe user wants a plot.\n</thinking>\n## Plot\n\n![plot](attachment://content-abc12)\n",
            "* an item with `code`\n* another item\n\n```wl\nPlot[x, {x, 0, 1}]\n```\n| a | b |\n|---|---|\n| 1 | 2 |\n\n",
            "> a quote\n\n---\nI'll check (again).\n\nTOOLCALL: wl\n{}\nENDTOOLCALL\nRESULT\n1\nENDRESULT\n",
            "### Done with $x^2$"
        ],
        (* Images and code fences in blocks that keep them: *)
        "BlockImages" -> StringJoin[
            "* an item with ![icon](attachment://content-aaaaa) in it\n",
            "| a | ![b](attachment://content-bbbbb) |\n|---|---|\n| 1 | 2 |\n\n",
            "> quoted ![c](attachment://content-ccccc)\n\n",
            "* a bullet with ```wl code\nnot a block\n```wl\nx\n```\nDone."
        ],
        (* Text after an image, a closing fence or a think tag on the same line, followed by a blank line: *)
        "TextAfterBlocks" -> StringJoin[
            "Here is the plot ![Plot of Sin](attachment://content-61m1i) of the function.\n\nThe curve is periodic.\n\n",
            "```wl\nx = 1\n``` and that is it.\n\nNext we look at y.\n\n",
            "<think>\nhmm\n</think>The answer is 42.\n\nThat is all.\n\n",
            (* Emphasized text and links before the paragraph break: *)
            "![Plot of Sin](attachment://content-61m1i) *Figure 1: the sine function*\n\nThe curve is periodic.\n\n",
            "```wl\nx = 1\n``` and see [`Plot`](paclet:ref/Plot)\n\nNext we look at y.\n\n",
            "<think>\nhmm\n</think>The answer is **42**\n\nThat is all."
        ],
        "CRLF" -> StringJoin[
            "Here is some code:\r\n\r\n```wl\r\nPlot[x, {x, 0, 1}]\r\n```\r\n\r\nAnd an image:\r\n\r\n",
            "![plot](attachment://content-abcde)\r\n\r\n<think>\r\nhmm\r\n</think>\r\nThe end of the text."
        ],
        (* A result appended to the dynamic content (e.g. after a tool call with invalid arguments): *)
        "TextAfterResult" -> StringJoin[
            "Let me check.\n\nTOOLCALL: web_search\n{\"query\": x}\nENDARGUMENTS\nENDTOOLCALL\nRESULT\nInvalid.\n",
            "ENDRESULT(a1b2c3)\n\nThat did not work, so here is the answer.\n\nDone with it."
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
(*Consistency*)

(* The static parts never change the formatted response. A simple tool call is only seen as one before its result if it
   names a tool, so the simple tool calls are only checked with tool names (a result is only added for a tool): *)
VerificationTest[
    Flatten[
        Table[
            If[ name === "SimpleToolCallArguments" && ! tools, Nothing, With[
                {
                    result = If[ tools,
                        ssWithToolNames @ ssInconsistent @ ssStream @ ssChunks[ $ssCorpora[ name ], seed, max ],
                        ssInconsistent @ ssStream @ ssChunks[ $ssCorpora[ name ], seed, max ]
                    ]
                },
                If[ result === { }, { }, { { name, seed, max, tools } } ]
            ] ],
            { name, Keys @ $ssCorpora },
            { seed, 3 },
            { max, { 3, 11, 40 } },
            { tools, { False, True } }
        ],
        4
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-Consistent"
]

(* No static part ends in a tool call that isn't finished: *)
VerificationTest[
    Flatten @ Table[
        ssWithToolNames @ Select[
            ssStream[ ssChunks[ $ssCorpora[ name ], seed, 7 ] ][ "Static" ],
            Function[
                static,
                Or[
                    StringCount[ static, "TOOLCALL:" ] > StringCount[ static, "ENDRESULT" ],
                    StringContainsQ[ static, "/create_nb" ] && StringFreeQ[ static, "ENDRESULT" ]
                ]
            ]
        ],
        { name, { "ToolCalls", "ToolCallArguments", "SimpleToolCallArguments" } },
        { seed, 3 }
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-NoOpenToolCalls"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Static Parts*)

(* Finished parts are written as static content while streaming: *)
VerificationTest[
    Module[ { static },
        static = StringJoin @ ssStream[ ssChunks[ $ssCorpora[ "Markdown" ], 1, 5 ] ][ "Static" ];
        {
            StringContainsQ[ static, "```wl\nm = {{2, -1}, {-1, 2}};\nEigenvalues[m]\n```" ],
            StringContainsQ[ static, "```\nplain block without a language\n```" ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-CodeBlocks"
]

(* A tool call is written as static content once its result is in the response, and so is the code block after it: *)
VerificationTest[
    Module[ { static },
        static = ssStream[ ssChunks[ $ssCorpora[ "ToolCallArguments" ], 2, 6 ] ][ "Static" ];
        {
            AnyTrue[ static, StringContainsQ[ #, "ENDRESULT(9f8e7d)" ] & ],
            StringContainsQ[ StringJoin @ static, "```wl\nNotebookOpen[nb]\n```" ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-ToolCalls"
]

(* A finished think block is written as static content, so the rest of the response isn't in it: *)
VerificationTest[
    Table[
        Module[ { result, static },
            result = ssStream @ ssChunks[ $ssCorpora[ name ], seed, 9 ];
            static = StringJoin @ result[ "Static" ];
            {
                StringContainsQ[ static, "</think>" | "</thinking>" ],
                AllTrue[ result[ "Static" ], StringCount[ #, "<think" ] === StringCount[ #, "</think" ] & ]
            }
        ],
        { name, { "Thinking", "Reasoning", "Blocks" } },
        { seed, 2 }
    ],
    { { { True, True } .. } .. },
    SameTest -> MatchQ,
    TestID   -> "StreamingSplit-ThinkBlocks"
]

(* :!CodeAnalysis::EndBlock:: *)
