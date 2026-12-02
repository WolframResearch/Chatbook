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

(* In main desktop notebooks, the chat output cell has its final form while a response streams: completed parts are
   written to the cell in place of the streaming display (the tail), and the cell isn't rewritten when the response is
   finished. See "In-Place Chat Output" in SendChat.wl. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    $inPlaceSettings = <|
        "AutoFormat"            -> True,
        "StreamingOutputMethod" -> Automatic,
        "ToolMethod"            -> Automatic,
        "ProcessingFunctions"   -> <| |>
    |>;

    (* Evaluates `eval` as a chat in a main desktop notebook would. Chats leave $ChatHandlerData set globally, so it's
       reset here in case another test file left a different tool method: *)
    withChat // Attributes = { HoldFirst };
    withChat[ eval_ ] := Block[
        {
            $WorkspaceChat                                  = False,
            $SidebarChat                                    = False,
            $AutomaticAssistance                            = False,
            Wolfram`Chatbook`$ChatHandlerData               = <| |>,
            Wolfram`Chatbook`Common`$cloudNotebooks         = False,
            Wolfram`Chatbook`Common`$headlessChat           = False,
            Wolfram`Chatbook`Common`$alwaysOpen             = False,
            Wolfram`Chatbook`SendChat`Private`$settings     = $inPlaceSettings,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit = True,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplitChecked = None
        },
        eval
    ];

    (* Joins adjacent strings and drops empty ones, which doesn't change how text data is displayed: *)
    normalizeTextData[ items_List ] := DeleteCases[
        Flatten @ Replace[ Split[ items, StringQ[ #1 ] && StringQ[ #2 ] & ], s: { __String } :> StringJoin @ s, { 1 } ],
        ""
    ];

    (* Formats the parts of `text` that would be written while streaming, and the rest at the end: *)
    formatInParts[ text_String ] := withChat @ Module[ { parts, n },
        parts = DeleteCases[ StringSplit[ text, Wolfram`Chatbook`Common`$dynamicSplitRules, All ], "" ];
        n = Length @ parts;
        normalizeTextData @ Flatten @ MapIndexed[
            Wolfram`Chatbook`SendChat`Private`formatStaticChunk[
                $inPlaceSettings,
                #1,
                Which[ n === 1, True, First @ #2 === 1, Left, First @ #2 === n, Right, True, False ]
            ] &,
            parts
        ]
    ];

    formatWhole[ text_String ] := withChat @ normalizeTextData @ Block[
        { Wolfram`Chatbook`Common`$dynamicText = False },
        Wolfram`Chatbook`Common`reformatTextData @ text
    ];

    $inPlaceTexts = {
        StringJoin[
            "Here is some code:\n\n```wl\nPlot[x, {x, 0, 1}]\n```\n\nAnd more **bold** text.\n\n",
            "![img](https://example.com/a.png)\n\nThe end."
        ],
        "Intro.\n\n```wl\n1 + 1\n```\n\n```python\nprint(1)\n```\nDone.",
        "Plain text with *italic* and no blocks.",
        "Text before code\n```wl\nx\n```",
        "```wl\nx\n```\nText after code"
    };

    (* A chat output cell that streams in a test notebook, with $container as its container: *)
    createStreamingOutput[ ] := withChat @ Module[ { cell, expr },
        $container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
        expr = Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
            $container,
            <| $inPlaceSettings, "Container" :> $container, "CellObject" :> cell, "Task" :> None |>,
            { }
        ];
        SelectionMove[ $TestNotebook, After, Notebook ];
        NotebookWrite[ $TestNotebook, expr ];
        cell = Last @ Cells @ $TestNotebook
    ];

    streamText[ cell_, text_String ] := withChat @ Scan[
        Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ $container, cell, #, # ] &,
        StringPartition[ text, UpTo[ 5 ] ]
    ];

    (* The cell contents, without the tail: *)
    staticContent[ cell_CellObject ] := normalizeTextData @ DeleteCases[
        First @ First @ NotebookRead @ cell,
        Cell[ BoxData[ FormBox[ DynamicModuleBox[ ___, BoxID -> "DynamicTextDisplay", ___ ], TextForm ] ], ___ ]
    ];

    tailCount[ cell_CellObject ] := Count[ NotebookRead @ cell, BoxID -> "DynamicTextDisplay", Infinity ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Formatting*)

(* The parts that are written while streaming give the same cell contents as formatting the whole response: *)
VerificationTest[
    Select[ $inPlaceTexts, formatInParts @ # =!= formatWhole @ # & ],
    { },
    SameTest -> MatchQ,
    TestID   -> "FormatStaticChunk-Matches-Whole-Response"
]

VerificationTest[
    withChat @ {
        Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ $inPlaceSettings,
        Block[ { $SidebarChat = True }, Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ $inPlaceSettings ],
        Block[ { $WorkspaceChat = True }, Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ $inPlaceSettings ],
        Block[ { $AutomaticAssistance = True }, Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ $inPlaceSettings ],
        Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ <| $inPlaceSettings, "StreamingOutputMethod" -> "FullDynamic" |>,
        Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ <|
            $inPlaceSettings,
            "ProcessingFunctions" -> <| "FormatChatOutput" -> (#1 &) |>
        |>
    },
    { True, True, True, False, False, False },
    SameTest -> MatchQ,
    TestID   -> "InPlaceOutputQ"
]

(* A pending tool call is a "ChatToolCallPending" template, which shows progress instead of a result, and it isn't
   labeled as cancelled: *)
VerificationTest[
    withChat @ Module[ { pending },
        pending = Block[ { Wolfram`Chatbook`Common`$pendingToolCall = True },
            Wolfram`Chatbook`SendChat`Private`formatStaticChunk[
                $inPlaceSettings,
                "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n",
                False
            ]
        ];
        {
            Cases[ pending, Cell[ _, style_String, ___ ] :> style ],
            Cases[ pending, TemplateBox[ args_, "ChatToolCallPending", ___ ] :> args, Infinity ],
            FreeQ[ pending, "FormattingToolCancelled" | "FormattingToolCancelledTemplate" | "Cancelled" ]
        }
    ],
    { { "InlineToolCall" }, { { "WolframLanguageEvaluator", "Wolfram Language Evaluator", _ } }, True },
    SameTest -> MatchQ,
    TestID   -> "PendingToolCall-Progress"
]

(* The tail has nothing that runs in the kernel on its own: an Initialization would make the front end start a new kernel
   after a quit, and an asynchronous DynamicWrapper leaves the cell marked as evaluating (see inPlaceTailDynamicModule).
   Like the streaming display in other outputs (see the ActiveDynamic tests in StreamingDisplay.wlt), it only tracks its
   trigger: *)
VerificationTest[
    withChat @ Module[ { container, cell, tail },
        container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
        Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
            container,
            <| $inPlaceSettings, "Container" :> container, "CellObject" :> cell, "Task" :> None |>,
            { }
        ];
        tail = container[ "TailCell" ];
        {
            Count[ tail, _DynamicModuleBox, Infinity ],
            FreeQ[ tail, Initialization | Deinitialization | DynamicWrapperBox | SynchronousUpdating ],
            (* Only formats again when the content changed: *)
            ! FreeQ[ tail, Hash ],
            Cases[ tail, DynamicBox[ _, opts___ ] :> Lookup[ { opts }, UpdateInterval ], Infinity ],
            Cases[
                tail,
                DynamicBox[ _, ___, TrackedSymbols :> { t_Symbol }, ___ ] :>
                    HoldComplete @ t === container[ "DynamicTrigger" ],
                Infinity
            ]
        }
    ],
    { 1, True, True, { 0.5 }, { True } },
    SameTest -> MatchQ,
    TestID   -> "InPlaceTail-No-Kernel-Side-Code"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Front End*)
(* Known false splits of $dynamicSplitRules (see Formatting/Rules.wl) give parts that don't match the whole response's
   formatting, so the finished cell is rewritten with the whole response. Each text is streamed in chunks of 1-6
   characters: *)
VerificationTest[
    Flatten @ Table[
        WithTestNotebook[ Module[ { cell, written = None, settings },
            cell = createStreamingOutput[ ];
            withChat @ Scan[
                Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ $container, cell, #, # ] &,
                StringPartition[ text, UpTo[ size ] ]
            ];
            settings = <|
                $inPlaceSettings,
                "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |>
            |>;
            Block[ { $inPlaceSettings = settings },
                withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ settings, $container, cell ]
            ];
            MatchQ[ written, Cell[ TextData[ t_ ], "ChatOutput", ___ ] /; normalizeTextData @ Flatten @ { t } ===
                formatWhole @ StringTrim @ text ]
        ], { } ],
        {
            text,
            {
                "To embed an image, write `![alt text](path/to/image.png)` in your README.",
                "Example:\n\n```markdown\n![alt](a.png)\n```\n\nDone."
            }
        },
        { size, 6 }
    ],
    ConstantArray[ True, 12 ],
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-False-Splits-Rewritten"
]

VerificationTest[
    WithTestNotebook[ Module[ { cell, text, afterStream, final },
        cell = createStreamingOutput[ ];
        text = $inPlaceTexts[[ 2 ]];
        streamText[ cell, text ];
        afterStream = { tailCount @ cell, Count[ staticContent @ cell, Cell[ _, "ChatCodeBlock", ___ ] ] };
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        final = NotebookRead @ cell;
        {
            afterStream,
            (* The same cell, now with the whole response formatted as usual and no tail: *)
            cell === Last @ Cells @ $TestNotebook,
            tailCount @ cell,
            normalizeTextData @ First @ First @ final === formatWhole @ text,
            final[[ 2 ]],
            FreeQ[ final, CellDingbat | Editable | Selectable | PrivateCellOptions ],
            AbsoluteCurrentValue[ cell, { TaggingRules, "CellToStringData" } ] === StringTrim @ text
        }
    ], { } ],
    { { 1, 2 }, True, 0, True, "ChatOutput", True, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Stream-And-Finish-In-Place"
]

(* The feedback buttons are shown on a finished output, as they are on a rewritten one: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell },
        cell = createStreamingOutput[ ];
        streamText[ cell, "Some text." ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        AbsoluteCurrentValue[ cell, { CellTrayWidgets, "ChatFeedback", "Visible" } ]
    ], { } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Finished-In-Place-Feedback-Visible"
]

(* Completed parts are written before the tail, so the tail's box stays the same while the response streams. Replacing
   it while the front end waited for its Dynamic's result crashed the front end (15.0.1 and 16.0): *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, box },
        cell = createStreamingOutput[ ];
        streamText[ cell, "Intro.\n\n" ];
        box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, "DynamicTextDisplay" ];
        streamText[ cell, StringDrop[ $inPlaceTexts[[ 2 ]], 8 ] ];
        {
            MatchQ[ box, _BoxObject ],
            box === Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, "DynamicTextDisplay" ],
            Count[ staticContent @ cell, Cell[ _, "ChatCodeBlock", ___ ], Infinity ],
            tailCount @ cell
        }
    ], { } ],
    { True, True, 2, 1 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Tail-Kept-While-Streaming"
]

(* If the written parts don't give the whole response's formatting (here, the response is changed after streaming), the
   cell is rewritten with the whole response. The "WriteChatOutputCell" processing function gets the new cell, since the
   default one needs the chat input before the output: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, written, settings },
        cell = createStreamingOutput[ ];
        streamText[ cell, $inPlaceTexts[[ 2 ]] ];
        $container[ "FullContent" ] = "Different text.";
        settings = <| $inPlaceSettings, "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |> |>;
        Block[ { $inPlaceSettings = settings },
            withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ settings, $container, cell ]
        ];
        { tailCount @ cell, written }
    ], { } ],
    { 1, Cell[ TextData @ { ___, "Different text.", ___ }, "ChatOutput", ___ ] },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Rewrites-When-Parts-Differ"
]

(* An empty response isn't finished in place, so the cell doesn't keep the tail: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell },
        cell = createStreamingOutput[ ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        tailCount /@ Cells @ $TestNotebook
    ], { } ],
    { 0 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Empty-Response"
]

(* Each output has a tail with the same BoxID, so boxes are only looked up in the given cell: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell1, cell2 },
        cell1 = createStreamingOutput[ ];
        cell2 = createStreamingOutput[ ];
        ParentCell @ ParentCell @ Wolfram`Chatbook`SendChat`Private`findOutputBox[ #, "DynamicTextDisplay" ] & /@
            { cell1, cell2 } === { cell1, cell2 }
    ], { } ],
    True,
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-FindOutputBox-In-Cell"
]

(* The chat is stopped when the output cell is deleted while a response streams: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, task },
        cell = createStreamingOutput[ ];
        task = SessionSubmit @ ScheduledTask[ Null, { 100 } ];
        Block[ { Wolfram`Chatbook`Common`$lastTask = task },
            streamText[ cell, "Some text " ];
            NotebookDelete @ cell;
            $container[ "CellCheckTime" ] = 0;
            streamText[ cell, "and more." ]
        ];
        MemberQ[ Tasks[ ], task ]
    ], { } ],
    False,
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Deleted-Cell-Stops-Chat"
]

(* The tail is an inline BoxData cell, which would get StandardForm styles (code font and spacing, and quotes on
   strings), so it's in TextForm. A line of text in it looks like the static text it's replaced with, and before any
   text arrives it shows nothing instead of "". (Long paragraphs in an inline cell still wrap a little earlier.) *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, text, withDisplay, render },
        cell = createStreamingOutput[ ];
        text = "Text with \"quotes\", x + y -> z, a != b and f[x].";

        (* The tail, with `boxes` in place of its dynamic display: *)
        withDisplay[ boxes_ ] := Cell[
            TextData @ { $container[ "TailCell" ] /. _DynamicModuleBox :> boxes },
            "ChatOutput",
            CellDingbat -> None
        ];

        (* The inline cell adds blank space after the text, which is cropped: *)
        render[ expr_ ] := (
            SelectionMove[ $TestNotebook, After, Notebook ];
            NotebookWrite[ $TestNotebook, expr ];
            ImageCrop @ Rasterize @ Last @ Cells @ $TestNotebook
        );

        {
            AbsoluteCurrentValue[ First @ Cells @ cell, ShowStringCharacters ],
            render @ withDisplay @ Cell @ TextData @ { text } ===
                render @ Cell[ TextData @ { text }, "ChatOutput", CellDingbat -> None ],
            render @ withDisplay @ ToBoxes[ "" ] ===
                render @ Cell[ TextData @ { }, "ChatOutput", CellDingbat -> None ]
        }
    ], { } ],
    { False, True, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-InPlaceTail-Text-Style"
]

(* A tool call is written as a pending template as soon as it's requested, and replaced with the finished tool call
   when the result is available, keeping its open state (the "Open" tagging rule of the inline cell): *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, active, box, pending, finished, toolCells },
        cell = createStreamingOutput[ ];
        streamText[ cell, "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n" ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
            $container,
            $inPlaceSettings,
            cell,
            Wolfram`Chatbook`Common`toolRequestParser,
            None
        ];
        active = $container[ "ActiveToolCall" ];
        pending = NotebookRead @ cell;
        (* Open the pending tool call, as its button would: *)
        box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, active[ "BoxID" ] ];
        CurrentValue[ ParentCell @ box, { TaggingRules, "Open" } ] = True;
        (* The result is registered before it's added (see toolEvaluation): *)
        Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc123" ] = GenerateLLMToolResponse[
            LLMConfiguration @ <| "Tools" -> { LLMTool[ "wolfram_language_evaluator", { "code" -> "String" }, "4" & ] } |>,
            LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "2+2" }, "code" ]
        ];
        withChat @ Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, $inPlaceSettings, "4", "abc123" ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ $container, $inPlaceSettings ];
        finished = NotebookRead @ cell;
        toolCells = Cases[ finished, Cell[ _, "InlineToolCall", ___ ], Infinity ];
        {
            $container[ "DynamicContent" ],
            MatchQ[ box, _BoxObject ],
            Count[ pending, TemplateBox[ _, "ChatToolCallPending", ___, BoxID -> active[ "BoxID" ], ___ ], Infinity ],
            tailCount @ cell,
            Count[ finished, TemplateBox[ _, "ChatToolCallPending", ___ ] | TagBox[ _, "ChatbookActiveToolProgress"|"ChatbookPendingToolCall", ___ ], Infinity ],
            Cases[ toolCells, Cell[ BoxData @ TemplateBox[ { _, _, _, _, state_ }, "ChatToolCall", ___ ], ___ ] :> state ],
            Cases[ toolCells, Cell[ ___, TaggingRules -> KeyValuePattern[ "Open" -> open_ ], ___ ] :> open ],
            KeyExistsQ[ $container, "ActiveToolCall" ]
        }
    ], { } ],
    { "", True, 1, 1, 0, { "Finished" }, { True }, False },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call"
]

(* The open state comes from the inline cell, so a closed pending tool call stays closed: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, box },
        cell = createStreamingOutput[ ];
        streamText[ cell, "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"3+3\"}\nENDARGUMENTS\n" ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
            $container,
            $inPlaceSettings,
            cell,
            Wolfram`Chatbook`Common`toolRequestParser,
            None
        ];
        box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, $container[ "ActiveToolCall", "BoxID" ] ];
        {
            Wolfram`Chatbook`SendChat`Private`pendingToolCallOpenQ @ box,
            CurrentValue[ ParentCell @ box, { TaggingRules, "Open" } ] = True;
            Wolfram`Chatbook`SendChat`Private`pendingToolCallOpenQ @ box
        }
    ], { } ],
    { False, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call-Open-State"
]

(* The tool call that toolEvaluation found is used to split the dynamic content, so the tool call isn't parsed again
   (the parsers take about 0.3 s, since they look up all available tools). The parser is only used when the content
   doesn't end with it: *)
VerificationTest[
    Module[ { calls, parser, dynamic, call, catchNoToolCall },
        SetAttributes[ catchNoToolCall, HoldFirst ];
        catchNoToolCall[ eval_ ] := Catch[ eval, Wolfram`Chatbook`SendChat`Private`$noPendingToolCall ];
        calls  = 0;
        parser = ( calls++; Wolfram`Chatbook`Common`toolRequestParser @ # ) &;
        call    = "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n";
        dynamic = "Let me check.\n\n" <> call;
        {
            catchNoToolCall @ Wolfram`Chatbook`SendChat`Private`splitPendingToolCall[ dynamic, call, parser ],
            calls,
            catchNoToolCall @ Wolfram`Chatbook`SendChat`Private`splitPendingToolCall[ dynamic, "something else", parser ],
            calls,
            catchNoToolCall @ Wolfram`Chatbook`SendChat`Private`splitPendingToolCall[ "no tool call", None, parser ],
            catchNoToolCall @ Wolfram`Chatbook`SendChat`Private`splitPendingToolCall[ None, call, parser ]
        }
    ],
    {
        { "Let me check.\n\n", "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n" },
        0,
        { "Let me check.\n\n", "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n" },
        1,
        Null,
        Null
    },
    SameTest -> MatchQ,
    TestID   -> "SplitPendingToolCall-Uses-Found-Call"
]

(* A paged output (a chat input that was evaluated again) is also finished in place: its contents aren't rewritten, so
   a tool call that was opened stays open, and the response is added to the pages from the cell: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, after, pages },
        cell = createStreamingOutput[ ];
        CurrentValue[ cell, { TaggingRules, "PageData" } ] = <|
            "Pages"       -> <| 1 -> "previous" |>,
            "PageCount"   -> 1,
            "CurrentPage" -> 1,
            "PagedOutput" -> True
        |>;
        streamText[ cell, "Intro.\n\n```wl\n1 + 1\n```\n\nDone." ];
        $container[ "FullContent" ] = "Intro.\n\n```wl\n1 + 1\n```\n\nDone.";
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        after = NotebookRead @ cell;
        pages = CurrentValue[ cell, { TaggingRules, "PageData" } ];
        {
            cell === Last @ Cells @ $TestNotebook,
            tailCount @ cell,
            staticContent @ cell === normalizeTextData @ First @ First @ after,
            KeyTake[ pages, { "PageCount", "CurrentPage" } ],
            pages[ "Pages", 1 ],
            First @ Lookup[
                BinaryDeserialize @ BaseDecode @ pages[ "Pages", 2 ],
                "Response"
            ] === First @ First @ after
        }
    ], { } ],
    { True, 0, True, <| "PageCount" -> 2, "CurrentPage" -> 2 |>, "previous", True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Paged-Output-Finished-In-Place"
]

(* The open state of a tool call in a paged output survives the end of the response: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, toolCell },
        cell = createStreamingOutput[ ];
        CurrentValue[ cell, { TaggingRules, "PageData" } ] = <| "Pages" -> <| 1 -> "previous" |>, "PageCount" -> 1, "CurrentPage" -> 1 |>;
        streamText[ cell, "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n" ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
            $container,
            $inPlaceSettings,
            cell,
            Wolfram`Chatbook`Common`toolRequestParser,
            None
        ];
        Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc124" ] = GenerateLLMToolResponse[
            LLMConfiguration @ <| "Tools" -> { LLMTool[ "wolfram_language_evaluator", { "code" -> "String" }, "4" & ] } |>,
            LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "2+2" }, "code" ]
        ];
        withChat @ Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, $inPlaceSettings, "4", "abc124" ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ $container, $inPlaceSettings ];
        toolCell = First @ Cells[ cell, CellStyle -> "InlineToolCall" ];
        CurrentValue[ toolCell, { TaggingRules, "Open" } ] = True;
        streamText[ cell, "The answer is 4." ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        {
            cell === Last @ Cells @ $TestNotebook,
            CurrentValue[ #, { TaggingRules, "Open" } ] & /@ Cells[ cell, CellStyle -> "InlineToolCall" ],
            CurrentValue[ cell, { TaggingRules, "PageData", "PageCount" } ]
        }
    ], { } ],
    { True, { True }, 2 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Paged-Output-Keeps-Tool-Call-Open"
]

(* The sidebar and the assistant window don't write the output in place, but a pending tool call is still written as a
   static part before the streaming display, so it can be opened while the tool is evaluated. It's replaced with the
   finished tool call, and an opened tool call stays open when the cell is rewritten at the end: *)
VerificationTest[
    WithTestNotebook[ Module[ { settings, container, cell, staticQ, active, box, pending, finished, rewritten },
        settings = $inPlaceSettings;
        withChat @ Block[ { $WorkspaceChat = True },
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
            (* An assistant window output, with a stand-in for the streaming display (activeAIAssistantDynamicModule),
               whose initialization would delete the cell in a test kernel: *)
            SelectionMove[ $TestNotebook, After, Notebook ];
            NotebookWrite[
                $TestNotebook,
                Cell[
                    BoxData @ TemplateBox[
                        { Cell[ BoxData @ StyleBox[ DynamicModuleBox[ { }, "\"\"", BoxID -> "DynamicTextDisplay" ], "Text" ], Editable -> True ] },
                        "AssistantMessageBoxActive"
                    ],
                    "Output",
                    "ChatOutput"
                ]
            ];
            cell = Last @ Cells @ $TestNotebook;
            container[ "DynamicBoxObject" ] = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, "DynamicTextDisplay" ];
            container[ "DynamicContent" ] = "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n";
            container[ "FullContent" ] = container[ "DynamicContent" ];
            staticQ = {
                Wolfram`Chatbook`SendChat`Private`staticToolCallQ @ settings,
                Block[ { $WorkspaceChat = False }, Wolfram`Chatbook`SendChat`Private`staticToolCallQ @ settings ]
            };
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                container,
                settings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n"
            ];
            active  = container[ "ActiveToolCall" ];
            pending = NotebookRead @ cell;
            (* Open the pending tool call, as its button would: *)
            box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, active[ "BoxID" ] ];
            CurrentValue[ ParentCell @ box, { TaggingRules, "Open" } ] = True;
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc125" ] = GenerateLLMToolResponse[
                LLMConfiguration @ <| "Tools" -> { LLMTool[ "wolfram_language_evaluator", { "code" -> "String" }, "4" & ] } |>,
                LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "2+2" }, "code" ]
            ];
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, settings, "4", "abc125" ];
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ container, settings ];
            finished = NotebookRead @ cell;
            (* The cell is rewritten with the whole response at the end: *)
            rewritten = Wolfram`Chatbook`SendChat`Private`keepOpenToolCalls[
                cell,
                Cell[
                    TextData @ Block[ { Wolfram`Chatbook`Common`$dynamicText = False },
                        Wolfram`Chatbook`Common`reformatTextData @ container[ "FullContent" ]
                    ],
                    "ChatOutput"
                ]
            ]
        ];
        {
            staticQ,
            container[ "DynamicContent" ],
            Count[ pending, TemplateBox[ _, "ChatToolCallPending", ___, BoxID -> active[ "BoxID" ], ___ ], Infinity ],
            Count[ pending, s_String /; StringContainsQ[ s, "Let me check." ], Infinity ],
            (* The text before the tool call is in the same static part as the tool call, pending and finished, so it has
               the same line breaks: *)
            Count[ #, Cell[ TextData @ { _String? (StringContainsQ[ "Let me check." ]), Cell[ _, "InlineToolCall", ___ ], ___ }, ___ ], Infinity ] & /@
                { pending, finished },
            (* The part is trimmed, so it ends with the tool call, and it's followed by a line break, which is outside the
               tagged part, so it stays when the finished tool call replaces the part: *)
            {
                ! FreeQ[
                    pending,
                    { ___, TagBox[ Cell[ TextData @ { ___, Cell[ _, "InlineToolCall", ___ ] }, ___ ], "ChatbookPendingToolCall", ___ ], "\n", ___ }
                ],
                ! FreeQ[ finished, { ___, Cell[ TextData @ { ___, Cell[ _, "InlineToolCall", ___ ] }, ___ ], "\n", ___ } ]
            },
            (* The streaming display is still there, after the static parts: *)
            Count[ finished, BoxID -> "DynamicTextDisplay", Infinity ],
            Count[ finished, TemplateBox[ _, "ChatToolCallPending", ___ ] | TagBox[ _, "ChatbookPendingToolCall", ___ ], Infinity ],
            Cases[ finished, Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "Open" -> open_ ], ___ ] :> open, Infinity ],
            Cases[ rewritten, Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "Open" -> open_ ], ___ ] :> open, Infinity ],
            KeyExistsQ[ container, "ActiveToolCall" ]
        }
    ], { } ],
    { { True, False }, "", 1, 1, { 1, 1 }, { True, True }, 1, 0, { True }, { True }, False },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call-Static"
]

(* The chevrons of tool calls have their color (the light "Default2" color when not hovered), instead of being drawn black
   with an invalid color directive. The chevron is at the left of the rasterized tool call. This repository's stylesheet
   is used, since the front end may find another Chatbook paclet's. (Rasterizing a CellObject of an inline cell draws its
   graphics as invalid, so the cell expression is rasterized.) *)
VerificationTest[
    UsingFrontEnd @ Module[ { styleSheet, chevronPixels },
        styleSheet = With[ { dir = FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets" } },
            FrontEnd`FileName[ { dir }, "Chatbook.nb", CharacterEncoding -> "UTF-8" ]
        ];
        (* Counts of pixels near the chevron color and black in the first columns: *)
        chevronPixels[ args_, style_ ] := With[
            {
                px = Flatten[
                    ImageData @ ImageTake[
                        ColorConvert[
                            RemoveAlphaChannel @ Rasterize @ Notebook[
                                {
                                    Cell[
                                        TextData @ {
                                            Cell[ BoxData @ TemplateBox[ args, style ], "InlineToolCall", TaggingRules -> <| "Open" -> False |> ]
                                        },
                                        "ChatOutput",
                                        CellDingbat -> None,
                                        CellMargins -> 0
                                    ]
                                },
                                StyleDefinitions -> styleSheet
                            ],
                            "RGB"
                        ],
                        All,
                        { 1, 40 }
                    ],
                    1
                ]
            },
            {
                Count[ px, p_ /; ColorDistance[ RGBColor @@ p, RGBColor[ 0.702, 0.784, 0.831 ] ] < 0.05 ],
                Count[ px, p_ /; Max @ p < 0.2 ]
            }
        ];
        chevronPixels @@@ {
            { { "GenericTool", "Tool", "\"in\"", "\"out\"", "Finished" }, "ChatToolCall" },
            { { "GenericTool", "Tool", "\"in\"" }, "ChatToolCallPending" }
        }
    ],
    { { _Integer? ( GreaterThan[ 5 ] ), 0 }, { _Integer? ( GreaterThan[ 5 ] ), 0 } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-ToolCall-Chevron-Color"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Evaluation*)
VerificationTest[
    $toolCallText = "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n";
    (* Created here, since using LLMToolRequest the first time loads definitions that would replace the stubs below: *)
    $toolResponse = GenerateLLMToolResponse[
        LLMConfiguration @ <| "Tools" -> { LLMTool[ "wolfram_language_evaluator", { "code" -> "String" }, "4" & ] } |>,
        LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "2+2" }, "code" ]
    ];

    (* The tool call templates in a cell: *)
    toolCallStates[ expr_ ] := Join[
        Cases[ expr, TemplateBox[ _, "ChatToolCallPending", ___ ] :> "Pending", Infinity ],
        Cases[ expr, TemplateBox[ { _, _, _, _, state_ }, "ChatToolCall", ___ ] :> state, Infinity ]
    ];

    (* Runs toolEvaluation for $container, which streams in `cell` and ends with a tool call, with only the tool, the
       message construction and the request stubbed out. `result` is the tool's result and `submitted` is what
       chatSubmit gives. Returns the result, and the tool call states in the cell when the tool is evaluated, when the
       request is submitted and at the end: *)
    runToolEvaluation[ cell_, settings_, result_, submitted_ ] := Module[ { log },
        log = Internal`Bag[ ];
        withChat @ Block[
            {
                Wolfram`Chatbook`Common`$useLLMServices                   = True,
                Wolfram`Chatbook`Common`$lastTask                         = None,
                Wolfram`Chatbook`Common`$chatStopRequested                = False,
                Wolfram`Chatbook`Common`addHandlerArguments               = Null &,
                Wolfram`Chatbook`Common`applyHandlerFunction              = Null &,
                Wolfram`Chatbook`Common`removeBasePrompt                  = #1 &,
                Wolfram`Chatbook`Common`removeToolPreferencePrompt        = Identity,
                Wolfram`Chatbook`Common`constructMessages                 = #2 &,
                Wolfram`Chatbook`Common`setCurrentValue                   = Null &,
                Wolfram`Chatbook`SendChat`Private`makeToolResponseMessage = <| "Role" -> "User", "Content" -> #2 |> &,
                Wolfram`Chatbook`SendChat`Private`prepareMessagesForLLM   = #2 &,
                Wolfram`Chatbook`SendChat`Private`sendToolResponseQ       = True &,
                Wolfram`Chatbook`SendChat`Private`writeErrorCell          = (Internal`StuffBag[ log, "Error" ]; Null) &,
                GenerateLLMToolResponse = Function[
                    Internal`StuffBag[ log, "EvaluateTool" -> toolCallStates @ NotebookRead @ cell ];
                    result
                ],
                Wolfram`Chatbook`SendChat`Private`chatSubmit = Function[
                    Internal`StuffBag[ log, "ChatSubmit" -> toolCallStates @ NotebookRead @ cell ];
                    submitted
                ]
            },
            (* The Simple tool method reads the tool commands from here, which selectTools sets in a chat: *)
            Wolfram`Chatbook`$ChatHandlerData = <|
                "ChatNotebookSettings" -> settings,
                "ToolShortNames"       -> <| "wl" -> Wolfram`Chatbook`$DefaultTools[ "WolframLanguageEvaluator" ] |>
            |>;
            With[
                {
                    returned = Wolfram`Chatbook`SendChat`Private`toolEvaluation[
                        <| settings, "Data" -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "2+2?" |> } |> |>,
                        Unevaluated @ $container,
                        cell,
                        <| |>
                    ]
                },
                Append[ Internal`BagPart[ log, All ], "Result" -> returned ] -> toolCallStates @ NotebookRead @ cell
            ]
        ]
    ];

    (* Streams `text` and finishes the response, with a "WriteChatOutputCell" processing function that gives the cell
       if it's rewritten. Returns the cell if it's rewritten, and the cell contents: *)
    finishWith[ cell_, settings0_, text_String ] := Module[ { written = None, settings },
        settings = <| settings0, "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |> |>;
        Block[ { $inPlaceSettings = settings },
            streamText[ cell, text ];
            withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ settings, $container, cell ]
        ];
        { written, NotebookRead @ cell }
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ToolEvaluation-Definitions"
]

(* toolEvaluation writes the pending tool call before the tool is evaluated, and the finished one after the next request
   is submitted. The parts written in place then give the whole response's formatting, so the cell isn't rewritten: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, events, written, final },
        cell = createStreamingOutput[ ];
        streamText[ cell, $toolCallText ];
        $container[ "FullContent" ] = $toolCallText;
        events = runToolEvaluation[ cell, $inPlaceSettings, $toolResponse, "TestTask" ];
        { written, final } = finishWith[ cell, $inPlaceSettings, "The answer is 4." ];
        {
            events,
            written,
            tailCount @ cell,
            toolCallStates @ final,
            Count[ First @ final, s_String /; StringContainsQ[ s, "The answer is 4." ], Infinity ]
        }
    ], { } ],
    {
        { "EvaluateTool" -> { "Pending" }, "ChatSubmit" -> { "Pending" }, "Result" -> "TestTask" } -> { "Finished" },
        None,
        0,
        { "Finished" },
        1
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-ToolEvaluation-In-Place"
]

(* When the tool fails and the request fails too, the pending tool call is still replaced (with the failed tool call,
   which isn't an "InlineToolCall" template), and the error is written: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell },
        cell = createStreamingOutput[ ];
        streamText[ cell, $toolCallText ];
        $container[ "FullContent" ] = $toolCallText;
        runToolEvaluation[ cell, $inPlaceSettings, Failure[ "TestToolFailure", <| |> ], Failure[ "TestRequest", <| |> ] ]
    ], { } ],
    { "EvaluateTool" -> { "Pending" }, "ChatSubmit" -> { "Pending" }, "Error", "Result" -> _ } -> { },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-ToolEvaluation-Failures"
]

(* The Simple tool method writes the pending and finished tool calls in place too: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, settings, text, events, written, final },
        cell     = createStreamingOutput[ ];
        settings = <| $inPlaceSettings, "ToolMethod" -> "Simple" |>;
        text     = "Let me check.\n\n/wl\n2+2";
        Block[ { $inPlaceSettings = settings }, streamText[ cell, text ] ];
        $container[ "FullContent" ] = text;
        events = runToolEvaluation[ cell, settings, $toolResponse, "TestTask" ];
        { written, final } = finishWith[ cell, settings, "The answer is 4." ];
        { events, written, tailCount @ cell, toolCallStates @ final }
    ], { } ],
    {
        { "EvaluateTool" -> { "Pending" }, "ChatSubmit" -> { "Pending" }, "Result" -> "TestTask" } -> { "Finished" },
        None,
        0,
        { "Finished" }
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-ToolEvaluation-Simple-Method"
]

(* A custom "FormatToolCall" gives other boxes, which are tagged with the BoxID while the tool call is pending: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, settings, pending, finished },
        cell     = createStreamingOutput[ ];
        settings = <| $inPlaceSettings, "ProcessingFunctions" -> <| "FormatToolCall" -> (Framed[ "Custom tool call" ] &) |> |>;
        streamText[ cell, $toolCallText ];
        withChat @ Block[ { Wolfram`Chatbook`$ChatHandlerData = <| "ChatNotebookSettings" -> settings |> },
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
                $container,
                settings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                None
            ];
            pending = NotebookRead @ cell;
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc126" ] = $toolResponse;
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, settings, "4", "abc126" ];
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ $container, settings ]
        ];
        finished = NotebookRead @ cell;
        {
            Count[ pending, TagBox[ b_ /; ! FreeQ[ b, _String? (StringContainsQ[ "Custom tool call" ]) ], "ChatbookPendingToolCall", ___, BoxID -> _String, ___ ], Infinity ],
            Count[ finished, TagBox[ _, "ChatbookPendingToolCall", ___ ], Infinity ],
            Count[ finished, Cell[ b_ /; ! FreeQ[ b, _String? (StringContainsQ[ "Custom tool call" ]) ], "InlineToolCall", ___ ], Infinity ],
            KeyExistsQ[ $container, "ActiveToolCall" ]
        }
    ], { } ],
    { 1, 0, 1, False },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Custom-FormatToolCall"
]

(* A refused response discards the output so far, which is already in the cell, so the cell is rewritten with the
   refusal notice (see handleRefusal): *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, written = None, settings },
        cell = createStreamingOutput[ ];
        streamText[ cell, $inPlaceTexts[[ 2 ]] ];
        settings = <| $inPlaceSettings, "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |> |>;
        Block[ { $inPlaceSettings = settings, Wolfram`Chatbook`SendChat`Private`checkResponse = Null & },
            withChat @ Wolfram`Chatbook`SendChat`Private`handleRefusal[
                settings,
                Unevaluated @ $container,
                cell,
                { },
                <| "FullContent" -> ProgressIndicator[ ], "DynamicContent" -> None |>,
                <| "explanation" -> "Test refusal." |>,
                <| |>
            ];
            withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ settings, $container, cell ]
        ];
        {
            $container[ "RewriteOnFinish" ],
            MatchQ[ written, Cell[ TextData[ t_ ] /; ! FreeQ[ t, s_String /; StringContainsQ[ s, "Test refusal." ] ], "ChatOutput", ___ ] ],
            FreeQ[ written, "ChatCodeBlock" | s_String /; StringContainsQ[ s, "Intro." ] ]
        }
    ], { } ],
    { True, True, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Refusal-Rewrites"
]

(* Outputs that aren't written in place (e.g. with a custom "FormatChatOutput") in the sidebar write a pending tool call
   as a static part (like the assistant window, see FrontEnd-Pending-Tool-Call-Static) with the sidebar's output style,
   and replace it when it finishes: *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, active, pending, finished },
        withChat @ Block[ { $SidebarChat = True },
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
            SelectionMove[ $TestNotebook, After, Notebook ];
            NotebookWrite[
                $TestNotebook,
                Cell[
                    BoxData @ TemplateBox[
                        { Cell[ BoxData @ StyleBox[ DynamicModuleBox[ { }, "\"\"", BoxID -> "DynamicTextDisplay" ], "Text" ], Editable -> True ] },
                        "NotebookAssistant`Sidebar`AssistantMessageBoxActive"
                    ],
                    "NotebookAssistant`Sidebar`ChatOutput"
                ]
            ];
            cell = Last @ Cells @ $TestNotebook;
            container[ "DynamicBoxObject" ] = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, "DynamicTextDisplay" ];
            container[ "DynamicContent" ] = $toolCallText;
            container[ "FullContent" ] = $toolCallText;
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                container,
                $inPlaceSettings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                $toolCallText
            ];
            active  = container[ "ActiveToolCall" ];
            (* Only the pending part is read. In the front end that runs the tests, unlike an interactive one, reading the
               whole cell here makes it leave the pending tool call in place when the part is replaced (the part is
               followed by a line break, see writePendingToolCallAsStatic): *)
            pending = NotebookRead @ Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, active[ "ChunkBoxID" ] ];
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc127" ] = $toolResponse;
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, $inPlaceSettings, "4", "abc127" ];
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ container, $inPlaceSettings ];
            finished = NotebookRead @ cell
        ];
        {
            Wolfram`Chatbook`SendChat`Private`inPlaceOutputQ @ $inPlaceSettings,
            Count[ pending, TemplateBox[ _, "ChatToolCallPending", ___, BoxID -> active[ "BoxID" ], ___ ], Infinity ],
            Count[ #, Cell[ TextData @ { ___, Cell[ _, "InlineToolCall", ___ ], ___ }, "NotebookAssistant`Sidebar`ChatOutput", ___ ], Infinity ] & /@
                { pending, finished },
            Count[ finished, TemplateBox[ _, "ChatToolCallPending", ___ ], Infinity ],
            Cases[ finished, TemplateBox[ { _, _, _, _, state_ }, "ChatToolCall", ___ ] :> state, Infinity ],
            Count[ finished, BoxID -> "DynamicTextDisplay", Infinity ]
        }
    ], { } ],
    { False, 1, { 1, 1 }, 0, { "Finished" }, 1 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call-Sidebar"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Sidebar and Assistant Window*)

(* In the sidebar and the assistant window, the output is written in place in the editable inline cell of the message
   box, as in the finished output (see chatOutputMessageBox in SendChat.wl). The chat flags are only set while the cell
   is created: the handlers that write to it use the mode in the container. *)
VerificationTest[
    (* A streaming output in `mode` ("Sidebar" or "Workspace"), with $container as its container: *)
    createStreamingOutputIn[ mode_String ] := withChat @ Module[ { cell, expr },
        $container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
        expr = Wolfram`Chatbook`SendChat`Private`withChatOutputMode[
            mode,
            Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
                $container,
                <| $inPlaceSettings, "Container" :> $container, "CellObject" :> cell, "Task" :> None |>,
                { }
            ]
        ];
        SelectionMove[ $TestNotebook, After, Notebook ];
        NotebookWrite[ $TestNotebook, expr ];
        cell = Last @ Cells @ $TestNotebook
    ];

    (* The text data in the message box of a cell expression: *)
    messageBoxText[ Cell[ BoxData @ TemplateBox[ { Cell[ text_TextData, ___ ] }, _ ], ___ ] ] := text;
    messageBoxText[ _ ] := $Failed;

    formatWholeIn[ mode_String, text_String ] := withChat @ Wolfram`Chatbook`SendChat`Private`withChatOutputMode[
        mode,
        normalizeTextData @ Block[ { Wolfram`Chatbook`Common`$dynamicText = False }, Wolfram`Chatbook`Common`reformatTextData @ text ]
    ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "MessageBox-Definitions"
]

(* The streaming cell has the form of the finished one, with the tail in the message box: *)
VerificationTest[
    withChat @ Module[ { container, cells },
        cells = Table[
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
            {
                Wolfram`Chatbook`SendChat`Private`withChatOutputMode[
                    mode,
                    Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
                        container,
                        <| $inPlaceSettings, "Container" :> container, "CellObject" :> Null, "Task" :> None |>,
                        { }
                    ]
                ],
                container[ "InPlaceMode" ]
            },
            { mode, { "Sidebar", "Workspace" } }
        ];
        Replace[
            cells,
            {
                Cell[
                    BoxData @ TemplateBox[ { Cell[ TextData @ { tail_Cell }, Background -> None, Editable -> True, Selectable -> True ] }, template_ ],
                    style_,
                    opts___
                ],
                mode_
            } :> { template, style, mode, Count[ tail, BoxID -> "DynamicTextDisplay", Infinity ], Lookup[ { opts }, Selectable ] },
            { 1 }
        ]
    ],
    {
        { "NotebookAssistant`Sidebar`AssistantMessageBox", "NotebookAssistant`Sidebar`ChatOutput", "Sidebar", 1, False },
        { "AssistantMessageBox", "ChatOutput", "Workspace", 1, False }
    },
    SameTest -> MatchQ,
    TestID   -> "MessageBox-Active-Cell"
]

(* Parts are written into the message box as they complete, and the response is finished in the same cell, formatted for
   its mode (e.g. with the sidebar's code block template), with the options and tagging rules of a rewritten cell: *)
VerificationTest[
    Table[
        WithTestNotebook[ Module[ { cell, text, afterStream, final },
            cell = createStreamingOutputIn @ mode;
            text = $inPlaceTexts[[ 2 ]];
            streamText[ cell, text ];
            afterStream = {
                tailCount @ cell,
                Count[ messageBoxText @ NotebookRead @ cell, Cell[ _, "ChatCodeBlock", ___ ], Infinity ]
            };
            withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
            final = NotebookRead @ cell;
            {
                afterStream,
                cell === Last @ Cells @ $TestNotebook,
                tailCount @ cell,
                normalizeTextData @ First @ messageBoxText @ final === formatWholeIn[ mode, text ],
                final[[ 1, 1, 2 ]],
                final[[ 2 ]],
                FreeQ[ final, CellDingbat | PrivateCellOptions | CellTrayWidgets, { 1 } ],
                Lookup[ Options @ final, { Editable, Selectable }, Inherited ],
                AbsoluteCurrentValue[ cell, { TaggingRules, "CellToStringData" } ] === StringTrim @ text
            }
        ], { } ],
        { mode, { "Sidebar", "Workspace" } }
    ],
    {
        { { 1, 2 }, True, 0, True, "NotebookAssistant`Sidebar`AssistantMessageBox", "NotebookAssistant`Sidebar`ChatOutput", True, { Inherited, Inherited }, True },
        { { 1, 2 }, True, 0, True, "AssistantMessageBox", "ChatOutput", True, { Inherited, Inherited }, True }
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-MessageBox-Stream-And-Finish-In-Place"
]

(* The sidebar's code blocks are formatted with its template, also when the chunk handlers run without the sidebar flag
   (the chat flags aren't set in the handlers): *)
VerificationTest[
    WithTestNotebook[ Module[ { cell },
        cell = createStreamingOutputIn[ "Sidebar" ];
        streamText[ cell, "Intro.\n\n```wl\n1 + 1\n```\n\nMore text" ];
        {
            Count[ NotebookRead @ cell, TemplateBox[ _, "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", ___ ], Infinity ],
            Count[ NotebookRead @ cell, TemplateBox[ _, "ChatCodeBlockTemplate", ___ ], Infinity ]
        }
    ], { } ],
    { 1, 0 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Sidebar-Code-Block-Template"
]

(* A tool call in the assistant window is written in place while pending, and finished in place, so the cell isn't
   rewritten: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, events, written, final },
        cell = createStreamingOutputIn[ "Workspace" ];
        streamText[ cell, $toolCallText ];
        $container[ "FullContent" ] = $toolCallText;
        events = runToolEvaluation[ cell, $inPlaceSettings, $toolResponse, "TestTask" ];
        { written, final } = finishWith[ cell, $inPlaceSettings, "The answer is 4." ];
        {
            events,
            written,
            tailCount @ cell,
            toolCallStates @ final,
            Count[ messageBoxText @ final, s_String /; StringContainsQ[ s, "The answer is 4." ], Infinity ]
        }
    ], { } ],
    {
        { "EvaluateTool" -> { "Pending" }, "ChatSubmit" -> { "Pending" }, "Result" -> "TestTask" } -> { "Finished" },
        None,
        0,
        { "Finished" },
        1
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-MessageBox-ToolEvaluation-In-Place"
]

(* A paged output (a chat input that was evaluated again) reads the new page from the message box: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, pages },
        cell = createStreamingOutputIn[ "Sidebar" ];
        CurrentValue[ cell, { TaggingRules, "PageData" } ] = <|
            "Pages"       -> <| 1 -> BaseEncode @ BinarySerialize @ TextData @ { "Old page." } |>,
            "PageCount"   -> 1,
            "CurrentPage" -> 1,
            "PagedOutput" -> True
        |>;
        streamText[ cell, "New page." ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        pages = CurrentValue[ cell, { TaggingRules, "PageData" } ];
        {
            tailCount @ cell,
            pages[ "PageCount" ],
            pages[ "CurrentPage" ],
            ! FreeQ[ BinaryDeserialize @ BaseDecode @ pages[ "Pages", 2 ], s_String /; StringContainsQ[ s, "New page." ] ]
        }
    ], { } ],
    { 0, 2, 2, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-MessageBox-Paged-Output"
]

(* :!CodeAnalysis::EndBlock:: *)
