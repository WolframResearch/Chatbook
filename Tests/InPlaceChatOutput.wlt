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
       reset here (to $testHandlerData) in case another test file left a different tool method: *)
    withChat // Attributes = { HoldFirst };
    $testHandlerData = <| |>;
    withChat[ eval_ ] := Block[
        {
            $WorkspaceChat                                  = False,
            $SidebarChat                                    = False,
            $AutomaticAssistance                            = False,
            Wolfram`Chatbook`$ChatHandlerData               = $testHandlerData,
            Wolfram`Chatbook`Common`$cloudNotebooks         = False,
            Wolfram`Chatbook`Common`$headlessChat           = False,
            Wolfram`Chatbook`Common`$alwaysOpen             = False,
            Wolfram`Chatbook`SendChat`Private`$settings     = $inPlaceSettings,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit = True
        },
        eval
    ];

    (* Joins adjacent strings and drops empty ones, which doesn't change how text data is displayed: *)
    normalizeTextData[ items_List ] := DeleteCases[
        Flatten @ Replace[ Split[ items, StringQ[ #1 ] && StringQ[ #2 ] & ], s: { __String } :> StringJoin @ s, { 1 } ],
        ""
    ];

    (* The parts of `text` that would be written while streaming, and the rest: *)
    streamSplitParts[ text_String ] := Module[ { parts = { }, rest = "", state = None, split },
        Scan[
            Function[
                split = Wolfram`Chatbook`Common`streamingSplit[ rest <> #1, state ];
                state = Last @ split;
                If[ StringQ @ First @ split, AppendTo[ parts, First @ split ] ];
                rest = split[[ 2 ]]
            ],
            StringPartition[ text, UpTo[ 5 ] ]
        ];
        Append[ parts, rest ]
    ];

    (* Formats the parts of `text` that would be written while streaming, and the rest at the end: *)
    formatInParts[ text_String ] := withChat @ Module[ { parts, n },
        parts = DeleteCases[ streamSplitParts @ text, "" ];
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
        "Intro.\n\n```wl\n1 + 1\n```\n\n```python\nprint(1)\n```\nDone with both.",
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

    (* The tool call cells of an output, also those in work groups (see Formatting/WorkGroups.wl), which Cells only
       gives from the inline cells that contain them: *)
    toolCallCells[ cell_CellObject ] := Flatten @ {
        Cells[ cell, CellStyle -> "InlineToolCall" ],
        toolCallCells /@ Complement[ Cells @ cell, Cells[ cell, CellStyle -> "InlineToolCall" ] ]
    };

    (* The streaming display of the container's dynamic content, with `open` as the open state of a tool call whose
       arguments are streaming (the DynamicModule variable of the display). Gives the display and the new state: *)
    streamingDisplay // Attributes = { HoldFirst };
    streamingDisplay[ container_Symbol, open0_ ] := withChat @ Module[ { open = open0, display },
        display = Wolfram`Chatbook`SendChat`Private`withStreamingToolCallState[
            container,
            open,
            Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay[ container, Wolfram`Chatbook`FormatChatOutput, True ]
        ];
        { display, open }
    ];

    (* The text of the raw view of a streaming tool call: *)
    rawToolCallText[ display_ ] := Cases[ display, Cell[ TextData[ t_ ], "Text", "RawToolCall", ___ ] :> t, Infinity ];

    (* An assistant window output in the test notebook, with a stand-in for its streaming display (the display of
       activeAIAssistantDynamicModule would delete the cell in a test kernel), and a container for it with the static
       parts that the display would show: *)
    createAssistantWindowOutput[ ] := Module[ { cell, container },
        SelectionMove[ $TestNotebook, After, Notebook ];
        NotebookWrite[
            $TestNotebook,
            Cell[
                BoxData @ TemplateBox[
                    { Cell[ BoxData @ StyleBox[ GridBox @ { { DynamicModuleBox[ { }, "", BoxID -> "DynamicTextDisplay" ], "\"\"" } }, "Text" ], Editable -> True ] },
                    "AssistantMessageBoxActive"
                ],
                "Output",
                "ChatOutput"
            ]
        ];
        cell = Last @ Cells @ $TestNotebook;
        container = <|
            "DynamicContent"   -> None,
            "FullContent"      -> ProgressIndicator[ ],
            "UUID"             -> "test",
            "DynamicBoxObject" -> Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, "DynamicTextDisplay" ]
        |>;
        Wolfram`Chatbook`SendChat`Private`createStaticParts @ container;
        { cell, container }
    ];

    (* The static parts that the streaming display of the sidebar or the assistant window shows (see createStaticParts in
       SendChat.wl), as the cells written by staticChunkCell. These are the parts of the chunk in progress, which has all
       of them in these tests: *)
    staticParts[ container_Association ] := First /@ container[ "StaticParts", "Parts" ];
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
    { True, False, False, False, False, False },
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

(* A tool call whose arguments are streaming is closed by default and doesn't show its arguments. Opened, it shows the
   last lines of the tool call, with the strings of JSON arguments decoded: *)
VerificationTest[
    Module[ { container, closed, opened },
        container = <|
            "DynamicContent" -> StringJoin[
                "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"",
                StringRiffle[ Table[ "x" <> ToString @ i <> " = " <> ToString @ i <> ";", { i, 30 } ], "\\n" ]
            ],
            "FullContent" -> ""
        |>;
        closed = streamingDisplay[ container, False ];
        closed = { rawToolCallText @ First @ closed, FreeQ[ First @ closed, "x30 = 30;" ], container[ "StreamingToolCallOpen" ] };
        opened = streamingDisplay[ container, True ];
        opened = With[ { raw = rawToolCallText @ First @ opened },
            {
                Length @ raw,
                Length @ StringSplit[ First @ raw, "\n" ],
                StringSplit[ First @ raw, "\n" ][[ { 1, -1 } ]],
                container[ "StreamingToolCallOpen" ]
            }
        ];
        { closed, opened }
    ],
    { { { }, True, False }, { 1, 20, { "x11 = 11;", "x30 = 30;" }, True } },
    SameTest -> MatchQ,
    TestID   -> "StreamingToolCall-Closed-And-Opened"
]

(* While a work group is in progress, the streaming display leaves out the blocks at the start of the text, which belong
   to the group, and gives the label of the last one for the group's header (see dynamicTextDisplay). It shows no
   progress indicator when that leaves nothing to show: *)
VerificationTest[
    Module[ { container, display },
        display = Function[
            { content, group },
            container = <| "DynamicContent" -> content, "FullContent" -> "", If[ group, "WorkGroup" -> <| "Index" -> 1, "Items" -> { } |>, Nothing ] |>;
            With[ { d = First @ streamingDisplay[ container, False ] },
                {
                    ! FreeQ[ d, "ThoughtsOpener" | "ThinkingOpener" | "StreamingThoughts" | s_String /; StringContainsQ[ s, "Plan it" ] ],
                    ! FreeQ[ d, s_String /; StringContainsQ[ s, "Hello there" ] ],
                    ! FreeQ[ d, "PercolateProgressAnimation" ],
                    Lookup[ container, "WorkLabel", None ]
                }
            ]
        ];
        {
            display[ "<think>
**Plan it**
Some reasoning.
</think>

Hello there.", True ],
            display[ "<think>
**Plan it**
Some reasoning.", True ],
            display[ "<think>
**Plan it**
Some reasoning.
</think>

Hello there.", False ]
        }
    ],
    {
        { False, True, _, { "ThoughtsIcon", _ } },
        { False, False, False, { "ThoughtsIcon", _ } },
        { True, True, _, None }
    },
    SameTest -> MatchQ,
    TestID   -> "StreamingDisplay-Work-Group-Leading-Blocks"
]

(* The open state is only given to the chunk handlers while a streaming tool call is shown, and the display resets it
   to closed when they request it (after the tool call has been written): *)
VerificationTest[
    Module[ { container, afterReset },
        container = <| "DynamicContent" -> "No tool call here (yet).", "FullContent" -> "" |>;
        streamingDisplay[ container, True ];
        container[ "DynamicContent" ] = "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"1+";
        container[ "ResetStreamingToolCall" ] = True;
        afterReset = streamingDisplay[ container, True ];
        {
            container[ "StreamingToolCallOpen" ],
            Last @ afterReset,
            KeyExistsQ[ container, "ResetStreamingToolCall" ],
            rawToolCallText @ First @ afterReset
        }
    ],
    { False, False, False, { } },
    SameTest -> MatchQ,
    TestID   -> "StreamingToolCall-Reset"
]

(* A streaming tool call can't be opened before any of its arguments have arrived, as with a service tool call on the
   responses endpoint, which is only "TOOLCALL: name\n{" until the whole request arrives: *)
VerificationTest[
    Module[ { container },
        container = <| "DynamicContent" -> "", "FullContent" -> "" |>;
        Function[
            container[ "DynamicContent" ] = "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n" <> #;
            { Length @ rawToolCallText @ First @ streamingDisplay[ container, True ], container[ "StreamingToolCallOpen" ] }
        ] /@ { "{", "{\n ", "{\"" }
    ],
    { { 0, False }, { 0, False }, { 1, True } },
    SameTest -> MatchQ,
    TestID   -> "StreamingToolCall-No-Arguments-GH#2013"
]

(* The tail has nothing that runs in the kernel on its own: an Initialization would make the front end start a new kernel
   after a quit, and an asynchronous DynamicWrapper leaves the cell marked as evaluating (see inPlaceTailDynamicModule).
   Like the streaming display in other outputs (see the ActiveDynamic tests in StreamingDisplay.wlt), it only tracks its
   trigger, and the open state of a tool call whose arguments are streaming (see withStreamingToolCallState): *)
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
                DynamicBox[ _, ___, TrackedSymbols :> { t_Symbol, o_Symbol }, ___ ] :>
                    HoldComplete @ t === container[ "DynamicTrigger" ] &&
                        StringStartsQ[ SymbolName @ Unevaluated @ o, "toolCallOpen" ],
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
(* Texts that $dynamicSplitRules (the split before streamingSplit) split falsely. Their parts now match the whole
   response's formatting, so the cell is finished in place, without a rewrite. Each text is streamed in chunks of 1-6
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
            (* NotebookRead can give a box's options in a different order: *)
            And[
                written === None,
                SameQ @@ (
                    ReplaceAll[ #, TagBox[ b_, t_, opts__Rule ] :> TagBox[ b, t, Sequence @@ Sort @ { opts } ] ] & /@ {
                        normalizeTextData @ First @ First @ NotebookRead @ cell,
                        formatWhole @ text
                    }
                )
            ]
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
    TestID   -> "FrontEnd-Former-False-Splits-In-Place"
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
   when the result is available, keeping its open state (the "Open" tagging rule of the inline cell). This and the next
   tests are without work groups, which only get a tool call when it's finished (see
   FrontEnd-Work-Group-Started-By-Tool-Call): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, active, box, pending, finished, toolCells },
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
    ], { } ] ],
    { "", True, 1, 1, 0, { "Finished" }, { True }, False },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call"
]

(* A tool call that was opened while its arguments streamed is written as an open pending tool call, which stays open
   when it's finished, and the display is asked to show the next tool call closed: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, box, pendingOpen, reset, toolCells },
        cell = createStreamingOutput[ ];
        streamText[ cell, "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n" ];
        (* As the display does while the tool call is shown open (see withStreamingToolCallState): *)
        $container[ "StreamingToolCallOpen" ] = True;
        withChat @ Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
            $container,
            $inPlaceSettings,
            cell,
            Wolfram`Chatbook`Common`toolRequestParser,
            None
        ];
        box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, $container[ "ActiveToolCall", "BoxID" ] ];
        pendingOpen = Wolfram`Chatbook`SendChat`Private`pendingToolCallOpenQ @ box;
        reset = { $container[ "StreamingToolCallOpen" ], $container[ "ResetStreamingToolCall" ] };
        Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc125" ] = GenerateLLMToolResponse[
            LLMConfiguration @ <| "Tools" -> { LLMTool[ "wolfram_language_evaluator", { "code" -> "String" }, "4" & ] } |>,
            LLMToolRequest[ "wolfram_language_evaluator", { "code" -> "2+2" }, "code" ]
        ];
        withChat @ Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, $inPlaceSettings, "4", "abc125" ];
        toolCells = toolCallCells @ cell;
        { pendingOpen, reset, CurrentValue[ #, { TaggingRules, "Open" } ] & /@ toolCells }
    ], { } ] ],
    { True, { False, True }, { True } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Streaming-Tool-Call-Open-State"
]

(* A finished think block is written to the cell while the rest of the response streams: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, text, static },
        cell = createStreamingOutput[ ];
        text = "<think>\nLet me compute:\n```wl\n1+1\n```\nThat gives 2.\n</think>\nThe answer is 2, and";
        streamText[ cell, text ];
        static = staticContent @ cell;
        {
            tailCount @ cell,
            $container[ "DynamicContent" ],
            FreeQ[ static, "The answer is" ],
            FreeQ[ static, "ChatCodeBlock" ],
            StringContainsQ[ ToString[ static, InputForm ], "That gives 2" ]
        }
    ], { } ],
    { 1, "\nThe answer is 2, and", True, False, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Think-Block-Written-While-Streaming"
]

(* The open state comes from the inline cell, so a closed pending tool call stays closed: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, box },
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
    ], { } ] ],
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
        toolCell = First @ toolCallCells @ cell;
        CurrentValue[ toolCell, { TaggingRules, "Open" } ] = True;
        streamText[ cell, "The answer is 4." ];
        withChat @ Wolfram`Chatbook`SendChat`Private`writeFinalCell[ $inPlaceSettings, $container, cell ];
        {
            cell === Last @ Cells @ $TestNotebook,
            CurrentValue[ #, { TaggingRules, "Open" } ] & /@ toolCallCells @ cell,
            CurrentValue[ cell, { TaggingRules, "PageData", "PageCount" } ]
        }
    ], { } ],
    { True, { True }, 2 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Paged-Output-Keeps-Tool-Call-Open"
]

(* The sidebar and the assistant window don't write the output in place, but a pending tool call is still written as a
   static part before the streaming display, so it can be opened while the tool is evaluated. It's replaced with the
   finished tool call, and an opened tool call stays open when the cell is rewritten at the end. This is without work
   groups, which put the tool call in a group (see FrontEnd-Work-Group-Static): *)
VerificationTest[
    WithTestNotebook[ Module[ { settings, container, cell, staticQ, active, box, pendingOpen, pending, finished, rewritten },
        settings = $inPlaceSettings;
        withChat @ Block[ { $WorkspaceChat = True, Wolfram`Chatbook`Common`$workGroups = False },
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
            (* An assistant window output, with a stand-in for the streaming display (activeAIAssistantDynamicModule),
               which would delete the cell in a test kernel: *)
            SelectionMove[ $TestNotebook, After, Notebook ];
            NotebookWrite[
                $TestNotebook,
                Cell[
                    BoxData @ TemplateBox[
                        { Cell[ BoxData @ StyleBox[ GridBox @ { { DynamicModuleBox[ { }, "", BoxID -> "DynamicTextDisplay" ], "\"\"" } }, "Text" ], Editable -> True ] },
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
            (* As the display does while the tool call is shown open (see withStreamingToolCallState): *)
            container[ "StreamingToolCallOpen" ] = True;
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                container,
                settings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n"
            ];
            active  = container[ "ActiveToolCall" ];
            pending = NotebookRead @ cell;
            box = Wolfram`Chatbook`SendChat`Private`findOutputBox[ cell, active[ "BoxID" ] ];
            pendingOpen = Wolfram`Chatbook`SendChat`Private`pendingToolCallOpenQ @ box;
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
            pendingOpen,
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
    { { True, False }, "", True, 1, 1, { 1, 1 }, { True, True }, 1, 0, { True }, { True }, False },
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
   is submitted. The parts written in place then give the whole response's formatting, so the cell isn't rewritten. This
   and the next tests are without work groups (see FrontEnd-Work-Group-In-Place): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, events, written, final },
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
    ], { } ] ],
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
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell },
        cell = createStreamingOutput[ ];
        streamText[ cell, $toolCallText ];
        $container[ "FullContent" ] = $toolCallText;
        runToolEvaluation[ cell, $inPlaceSettings, Failure[ "TestToolFailure", <| |> ], Failure[ "TestRequest", <| |> ] ]
    ], { } ] ],
    { "EvaluateTool" -> { "Pending" }, "ChatSubmit" -> { "Pending" }, "Error", "Result" -> _ } -> { },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-ToolEvaluation-Failures"
]

(* The Simple tool method writes the pending and finished tool calls in place too: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, settings, text, events, written, final },
        cell     = createStreamingOutput[ ];
        settings = <| $inPlaceSettings, "ToolMethod" -> "Simple" |>;
        text     = "Let me check.\n\n/wl\n2+2";
        Block[ { $inPlaceSettings = settings }, streamText[ cell, text ] ];
        $container[ "FullContent" ] = text;
        events = runToolEvaluation[ cell, settings, $toolResponse, "TestTask" ];
        { written, final } = finishWith[ cell, settings, "The answer is 4." ];
        { events, written, tailCount @ cell, toolCallStates @ final }
    ], { } ] ],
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
    Block[ { Wolfram`Chatbook`Common`$workGroups = False }, WithTestNotebook[ Module[ { cell, settings, pending, finished },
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
    ], { } ] ],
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

(* The sidebar doesn't write the output in place, but writes a pending tool call as a static part (like the assistant
   window, see FrontEnd-Pending-Tool-Call-Static) with the sidebar's output style, and replaces it when it finishes. This
   is without work groups (see FrontEnd-Work-Group-Static): *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, active, pending, finished },
        withChat @ Block[ { $SidebarChat = True, Wolfram`Chatbook`Common`$workGroups = False },
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ ], "UUID" -> "test" |>;
            SelectionMove[ $TestNotebook, After, Notebook ];
            NotebookWrite[
                $TestNotebook,
                Cell[
                    BoxData @ TemplateBox[
                        { Cell[ BoxData @ StyleBox[ GridBox @ { { DynamicModuleBox[ { }, "", BoxID -> "DynamicTextDisplay" ], "\"\"" } }, "Text" ], Editable -> True ] },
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
            Count[ finished, BoxID -> "DynamicTextDisplay", Infinity ],
            (* The tool call is before the display's grid, not in it (see activeAIAssistantDynamicModule): *)
            Cases[
                finished,
                g_GridBox /; ! FreeQ[ g, BoxID -> "DynamicTextDisplay" ] :> FreeQ[ g, "InlineToolCall" ],
                Infinity
            ]
        }
    ], { } ],
    { False, 1, { 1, 1 }, 0, { "Finished" }, 1, { True } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Pending-Tool-Call-Sidebar"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Work Groups*)

(* A thought and a tool call are folded into a work group while the response streams (see "Work Groups" in SendChat.wl),
   and the text before and after them stays outside it. While the group is in progress, its header shows the time since
   it started. When the response is finished, the header says how long the group took, the group's inner tail is
   removed, and the output keeps the time for restoring the chat, without being rewritten: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, text, streaming, written, final, groups },
        cell = createStreamingOutput[ ];
        text = "Let me check.\n\n<think>\nPlan it.\n</think>\n\n" <> StringDrop[ $toolCallText, StringLength[ "Let me check.\n\n" ] ];
        streamText[ cell, text ];
        $container[ "FullContent" ] = text;
        streaming = NotebookRead @ cell;
        runToolEvaluation[ cell, $inPlaceSettings, $toolResponse, "TestTask" ];
        { written, final } = finishWith[ cell, $inPlaceSettings, "The answer is 4." ];
        groups = Cases[ final, Cell[ _, "ChatWorkGroup", ___ ], Infinity ];
        {
            Count[ streaming, Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
            Count[ streaming, TemplateBox[ { _? NumberQ, _ }, "ChatWorkGroupActiveHeader", ___ ], Infinity ],
            written,
            Length @ groups,
            Cases[ groups, TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s, Infinity ],
            FreeQ[ groups, "ChatWorkGroupActiveHeader" | _DynamicModuleBox ],
            (* The blocks are in the group, and the text isn't: *)
            Count[ groups, Cell[ _, "ThoughtsOpener" | "InlineToolCall", ___ ], Infinity ],
            Count[ groups, s_String /; StringContainsQ[ s, "Let me check." | "The answer is 4." ], Infinity ],
            Count[ First @ final, s_String /; StringContainsQ[ s, "Let me check." | "The answer is 4." ], Infinity ],
            CurrentValue[ cell, { TaggingRules, "WorkDurations" } ]
        }
    ], { } ],
    { 1, 1, None, 1, { _Integer }, True, 2, 0, 2, { _? NumberQ } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-In-Place"
]

(* Other runs are finished in place too: two tool calls in a row, a thought followed by a short answer (which isn't
   written before the response ends, see finishInPlaceWorkGroup), two groups, a response that ends with a tool call, and
   tool calls and thoughts as the service tool method and the Responses API write them, whose blocks are one line break
   apart however the whitespace between them was written (see insertWorkItems, GH#2045). Each step is streamed text, or
   "Tool" for a tool evaluation: *)
VerificationTest[
    Function[
        steps,
        WithTestNotebook[ Module[ { cell, written, final },
            cell = createStreamingOutput[ ];
            Scan[
                If[ # === "Tool", runToolEvaluation[ cell, $inPlaceSettings, $toolResponse, "TestTask" ], streamText[ cell, # ] ] &,
                Most @ steps
            ];
            { written, final } = finishWith[ cell, $inPlaceSettings, Last @ steps ];
            { written, Count[ final, Cell[ _, "ChatWorkGroup", ___ ], Infinity ] }
        ], { } ]
    ] /@ {
        { $toolCallText, "Tool", "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"3+3\"}\nENDARGUMENTS\n", "Tool", "Done." },
        { "Let me see.\n\n<think>\nx\n</think>\n\nDone." },
        { "<think>\na\n</think>\n\nSome text in the middle.\n\n<think>\nb\n</think>\n\nThe end." },
        { $toolCallText, "Tool", "" },
        {
            "Let me check.",
            "\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS",
            "Tool",
            "\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"3+3\"}\nENDARGUMENTS",
            "Tool",
            "Done."
        },
        {
            "<think type='summary' id='ip0001'>\nPlan it.\n</think>\n",
            "\nTOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS",
            "Tool",
            "<think type='summary' id='ip0002'>\nCheck it.\n</think>\n",
            "The answer is 4."
        }
    },
    { { None, 1 }, { None, 1 }, { None, 2 }, { None, 1 }, { None, 1 }, { None, 1 } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-In-Place-Runs"
]

(* A tool call in a work group is only written when it's finished, and the group's header shows it while it's evaluated
   (see writePendingToolCallInGroup). A tool call that was opened while its arguments streamed is opened when it's
   written. Here the lexer doesn't know the tool's short name (see FrontEnd-Work-Group-Tool-Call-After-Text for a real
   chat), so the group is only started when the pending tool call would be written, by toolEvaluation, where the chat's
   $settings isn't set: *)
VerificationTest[
    WithTestNotebook[ Module[ { cell, settings, pending, finished },
        cell     = createStreamingOutput[ ];
        settings = <| $inPlaceSettings, "ToolMethod" -> "Simple" |>;
        Block[ { $inPlaceSettings = settings }, streamText[ cell, "Let me check.

/wl
2+2" ] ];
        (* As the display does while the tool call is shown open (see withStreamingToolCallState): *)
        $container[ "StreamingToolCallOpen" ] = True;
        withChat @ Block[
            {
                Wolfram`Chatbook`SendChat`Private`$settings = None,
                Wolfram`Chatbook`$ChatHandlerData = <|
                    "ChatNotebookSettings" -> settings,
                    "ToolShortNames"       -> <| "wl" -> Wolfram`Chatbook`$DefaultTools[ "WolframLanguageEvaluator" ] |>
                |>
            },
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
                $container,
                settings,
                cell,
                Wolfram`Chatbook`Common`simpleToolRequestParser,
                None
            ];
            pending = NotebookRead @ cell;
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc130" ] = $toolResponse;
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, settings, "4", "abc130" ];
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ $container, settings ];
            finished = NotebookRead @ cell
        ];
        {
            Count[ pending, Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
            Count[ pending, TemplateBox[ _, "ChatToolCallPending", ___ ] | Cell[ _, "InlineToolCall", ___ ], Infinity ],
            Count[ pending, TemplateBox[ { _, _? (! FreeQ[ #, "Wolfram Language Evaluator" | "ToolIconCallWolframLanguageEvaluator" ] &) }, "ChatWorkGroupActiveHeader", ___ ], Infinity ],
            Cases[ finished, Cell[ _, "InlineToolCall", ___, TaggingRules -> KeyValuePattern[ "Open" -> open_ ], ___ ] :> open, Infinity ],
            KeyExistsQ[ $container, "ActiveToolCall" ],
            FreeQ[ { pending, finished }, Failure | "ChatbookInternal" ]
        }
    ], { } ],
    { 1, 0, 1, { True }, False, True },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Started-By-Tool-Call"
]

(* In a real chat the lexer knows the short names of the tools (see selectTools), so a tool call of the Simple tool
   method, or one in a code fence, starts the group while the response streams. The whitespace and the fence before the
   call stay before the group (see workRunStart), so the output is finished in place: *)
VerificationTest[
    Function[
        { settings, text },
        WithTestNotebook[ Module[ { cell, written, final },
            cell = createStreamingOutput[ ];
            Block[
                {
                    $inPlaceSettings = settings,
                    $testHandlerData = <|
                        "ChatNotebookSettings" -> settings,
                        "ToolShortNames"       -> <| "wl" -> Wolfram`Chatbook`$DefaultTools[ "WolframLanguageEvaluator" ] |>
                    |>
                },
                streamText[ cell, text ];
                runToolEvaluation[ cell, settings, $toolResponse, "TestTask" ];
                { written, final } = finishWith[ cell, settings, "The answer is 4." ]
            ];
            { written, Count[ final, Cell[ _, "ChatWorkGroup", ___ ], Infinity ] }
        ], { } ]
    ] @@@ {
        { <| $inPlaceSettings, "ToolMethod" -> "Simple" |>, "Let me check.

/wl
2+2" },
        { $inPlaceSettings, "Let me check.

```
" <> StringDrop[ $toolCallText, StringLength[ "Let me check.

" ] ] }
    },
    { { None, 1 }, { None, 1 } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Tool-Call-After-Text"
]

(* The start of a service tool call is followed by body chunks without text until its complete request arrives (see
   toolCallStartHandler). The tail finds the tool call's label after the start was written, and a body chunk without
   text shows it in the group's header (see updateWorkGroupLabel), in place and in the assistant window: *)
VerificationTest[
    Module[ { start, showsTool, emptyChunk },
        start      = "Let me check.\n\nTOOLCALL: wolfram_language_evaluator\n{";
        showsTool  = ! FreeQ[ #, "ToolIconCallWolframLanguageEvaluator" ] &;
        emptyChunk = <| "ExtractedBodyChunks" -> { } |>;
        {
            WithTestNotebook[ Module[ { cell, header, before, writes = 0 },
                cell   = createStreamingOutput[ ];
                header = Function[ Cases[ NotebookRead @ cell, TemplateBox[ _, "ChatWorkGroupActiveHeader", ___ ], Infinity ] ];
                streamText[ cell, start ];
                before = showsTool @ header[ ];
                (* As the display does, which finds the label of the current block: *)
                streamingDisplay[ $container, False ];
                withChat @ Wolfram`Chatbook`SendChat`Private`writeChunk[ emptyChunk, Dynamic @ $container, cell ];
                (* The next body chunks without text don't write the unchanged label again: *)
                Block[ { Wolfram`Chatbook`SendChat`Private`writeWorkGroupHeader = (writes++; Null) & },
                    withChat @ Wolfram`Chatbook`SendChat`Private`writeChunk[ emptyChunk, Dynamic @ $container, cell ]
                ];
                { Length @ header[ ], before, showsTool @ header[ ], writes }
            ], { } ],
            WithTestNotebook[ Module[ { cell, container, header, before },
                withChat @ Block[ { $WorkspaceChat = True },
                    { cell, container } = createAssistantWindowOutput[ ];
                    header = Function[ First[ List @@ container[ "WorkGroup", "State" ] ] ];
                    Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] & /@ StringPartition[ start, UpTo[ 5 ] ];
                    before = showsTool @ header[ ];
                    streamingDisplay[ container, False ];
                    Wolfram`Chatbook`SendChat`Private`writeChunk[ emptyChunk, Dynamic @ container, cell ];
                    { Length @ container[ "WorkGroupStates" ], before, showsTool @ header[ ] }
                ]
            ], { } ]
        }
    ],
    { { 1, False, True, 0 }, { 1, False, True } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Tool-Call-Start-Label"
]

(* The next response's chunks can be handled while the finished tool call is written (in its front end calls), so the
   tool call waits to be finished until it's written (see workToolCallPendingQ). The chunks are written after the group,
   also when the response ends with them: *)
VerificationTest[
    Function[
        rest,
        WithTestNotebook[ Module[ { cell, injected = False, active, written, final },
            cell = createStreamingOutput[ ];
            streamText[ cell, "<think>
Plan it.
</think>

" <> StringDrop[ $toolCallText, StringLength[ "Let me check.

" ] ] ];
            withChat @ Wolfram`Chatbook`SendChat`Private`writePendingToolCallInPlace[
                $container,
                $inPlaceSettings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                None
            ];
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc131" ] = $toolResponse;
            withChat @ Wolfram`Chatbook`SendChat`Private`appendToolResult[ $container, $inPlaceSettings, "4", "abc131" ];
            (* A chunk arrives while the writer formats the tool call (which makes front end calls): *)
            Internal`InheritedBlock[ { Wolfram`Chatbook`SendChat`Private`formatStaticChunk },
                PrependTo[
                    DownValues @ Wolfram`Chatbook`SendChat`Private`formatStaticChunk,
                    HoldPattern @ Wolfram`Chatbook`SendChat`Private`formatStaticChunk[ ___ ] /;
                        ! injected && (injected = True; streamText[ cell, "The answer is 4.

" ]; False) :> Null
                ];
                withChat @ Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ $container, $inPlaceSettings ]
            ];
            active = KeyExistsQ[ $container, "WorkGroup" ];
            { written, final } = finishWith[ cell, $inPlaceSettings, rest ];
            {
                injected,
                active,
                written,
                Count[ final, Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
                Count[ First @ final, s_String /; StringContainsQ[ s, "The answer is 4." ], Infinity ]
            }
        ], { } ]
    ] /@ { "More text.", "" },
    { { True, True, None, 1, 1 }, { True, True, None, 1, 1 } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Chunks-While-Finishing"
]

(* The assistant window (and the sidebar) folds a run into a work group too. The group is a static part that the
   streaming display shows (see createStaticParts), and Dynamics show its header and blocks from symbols (see
   workGroupDynamicCell), which get the thought, then the tool call when it's finished, and then the finished header.
   The cell is rewritten at the end, so nothing is written into it while the response streams: *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, initial, text, call, pending, finished, state, stateValues, dynamics },
        text = "Let me check.\n\n<think>\nPlan it.\n</think>\n\n" <> StringDrop[ $toolCallText, StringLength[ "Let me check.\n\n" ] ];
        call = "TOOLCALL: wolfram_language_evaluator\n{\"code\": \"2+2\"}\nENDARGUMENTS\n";
        stateValues = { };
        withChat @ Block[ { $WorkspaceChat = True },
            { cell, container } = createAssistantWindowOutput[ ];
            initial = NotebookRead @ cell;
            container[ "DynamicContent" ] = text;
            container[ "FullContent" ] = text;
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                container,
                $inPlaceSettings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                call
            ];
            pending = staticParts @ container;
            state = container[ "WorkGroup", "State" ];
            AppendTo[ stateValues, List @@ state ];
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc128" ] = $toolResponse;
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, $inPlaceSettings, "4", "abc128" ];
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ container, $inPlaceSettings ];
            finished = staticParts @ container;
            AppendTo[ stateValues, List @@ state ];
            (* As the chunk handlers do when text follows the run (see updateWorkGroup): *)
            Wolfram`Chatbook`SendChat`Private`finishWorkGroup[ container, cell, True ];
            AppendTo[ stateValues, List @@ state ]
        ];
        dynamics = Count[ #, d_DynamicBox /; ! FreeQ[ d, Wolfram`Chatbook`SendChat`Private`workGroupHeaderBoxes | Wolfram`Chatbook`SendChat`Private`workGroupContentBoxes ], Infinity ] &;
        {
            Count[ pending, Cell[ _, "ChatWorkGroup", ___ ], Infinity ],
            dynamics /@ { pending, finished },
            (* The text before the run is written outside the group, and the blocks are only in its symbol: *)
            Count[ pending, s_String /; StringContainsQ[ s, "Let me check." ], Infinity ],
            Count[ finished, Cell[ _, "ThoughtsOpener" | "InlineToolCall", ___ ], Infinity ],
            Count[ #[[ 2 ]], Cell[ _, "ThoughtsOpener", ___ ], Infinity ] & /@ stateValues,
            Cases[ #[[ 2 ]], TemplateBox[ { _, _, _, _, s_ }, "ChatToolCall", ___ ] :> s, Infinity ] & /@ stateValues,
            Replace[ First @ #, { TemplateBox[ _, name_, ___ ] :> name, _ -> None } ] & /@ stateValues,
            Wolfram`Chatbook`SendChat`Private`workGroupContentBoxes @ Last[ stateValues ][[ 2 ]],
            (* The finished group's symbols are kept until the response is finished, since the group still shows them: *)
            container[ "WorkGroupStates" ] === { state },
            KeyExistsQ[ container, "WorkGroup" ],
            KeyExistsQ[ container, "ActiveToolCall" ],
            NotebookRead @ cell === initial
        }
    ], { } ],
    {
        1,
        { 2, 2 },
        1,
        0,
        { 1, 1, 1 },
        { { }, { "Finished" }, { "Finished" } },
        { "ChatWorkGroupActiveHeader", "ChatWorkGroupActiveHeader", "ChatWorkGroupHeader" },
        RowBox @ { Cell[ _, ___ ], "\n", Cell[ _, ___ ] },
        True,
        False,
        False,
        True
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static"
]

(* When the response is finished, the cell of the sidebar or the assistant window is rewritten, without reading it:
   groups that were open stay open, which their symbols give (see workGroupOpenStates). The symbols of the groups and
   the static parts are cleared then, since the container outlives the response (see clearStreamingSymbols): *)
VerificationTest[
    WithTestNotebook[ Module[ { finish },
        finish[ opened_ ] := Module[ { container, cell, text, state, parts, reads = 0, written, settings },
            text = "<think>\nPlan it.\n</think>\n\nThe answer.";
            settings = <| $inPlaceSettings, "ProcessingFunctions" -> <| "WriteChatOutputCell" -> Function[ written = #2 ] |> |>;
            withChat @ Block[ { $WorkspaceChat = True },
                { cell, container } = createAssistantWindowOutput[ ];
                Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] & /@ StringPartition[ text, UpTo[ 6 ] ];
                state = First @ container[ "WorkGroupStates" ];
                parts = container[ "StaticParts", "Symbols" ];
                (* As the group's content Dynamic does when the group is open (see workGroupDynamicCell): *)
                If[ opened, Replace[ state, HoldComplete[ _, _, o_Symbol ] :> (o = True) ] ];
                (* Counts the reads of the cell (see keepOpenToolCalls): *)
                Internal`InheritedBlock[ { Wolfram`Chatbook`SendChat`Private`keepOpenToolCalls },
                    PrependTo[
                        DownValues @ Wolfram`Chatbook`SendChat`Private`keepOpenToolCalls,
                        HoldPattern @ Wolfram`Chatbook`SendChat`Private`keepOpenToolCalls[ _CellObject, _Cell ] /; (reads++; False) :> Null
                    ];
                    Wolfram`Chatbook`SendChat`Private`writeFinalCell[ settings, container, cell ]
                ]
            ];
            {
                reads,
                Cases[ written, TemplateBox[ { s_ }, "ChatWorkGroupHeader", ___ ] :> s, Infinity ],
                Count[ written, Cell[ ___, "ChatWorkGroup", ___, TaggingRules -> KeyValuePattern[ "WorkGroupOpen" -> True ], ___ ], Infinity ],
                (* The symbols have no values: *)
                MatchQ[ List @@ state, { __Symbol } ],
                Length @ parts > 1 && MatchQ[ Flatten[ List @@@ parts ], { __Symbol } ]
            }
        ];
        finish /@ { False, True }
    ], { } ],
    { { 0, { 1 }, 0, True, True }, { 0, { 1 }, 1, True, True } },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static-Finish"
]

(* The next response is requested before the finished tool call is written (see toolEvaluation), so its first chunks can
   arrive before that. They're only collected until the tool call is written into the group (see workToolCallPendingQ),
   and then the group is finished: *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, initial, text, state, waiting, finished },
        text = "<think>
Plan it.
</think>

" <> StringDrop[ $toolCallText, StringLength[ "Let me check.

" ] ];
        withChat @ Block[ { $WorkspaceChat = True },
            { cell, container } = createAssistantWindowOutput[ ];
            initial = NotebookRead @ cell;
            container[ "DynamicContent" ] = text;
            container[ "FullContent" ] = text;
            Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                container,
                $inPlaceSettings,
                cell,
                Wolfram`Chatbook`Common`toolRequestParser,
                "TOOLCALL: wolfram_language_evaluator
{\"code\": \"2+2\"}
ENDARGUMENTS
"
            ];
            state = container[ "WorkGroup", "State" ];
            Wolfram`Chatbook`Common`$toolEvaluationResults[ "abc129" ] = $toolResponse;
            Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, $inPlaceSettings, "4", "abc129" ];
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] & /@ { "The answer ", "is 4.

" };
            waiting = { KeyExistsQ[ container, "WorkGroup" ], container[ "DynamicContent" ] };
            Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ container, $inPlaceSettings ];
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, "More.", "More." ];
            finished = NotebookRead @ cell
        ];
        {
            waiting,
            Count[ state[[ 2 ]], Cell[ _, "ThoughtsOpener" | "InlineToolCall", ___ ], Infinity ],
            Replace[ First @ state, { TemplateBox[ _, name_, ___ ] :> name, _ -> None } ],
            KeyExistsQ[ container, "WorkGroup" ],
            (* The text is still streaming after the group: *)
            container[ "DynamicContent" ],
            finished === initial
        }
    ], { } ],
    {
        { True, _String? (StringContainsQ[ "The answer is 4." ]) },
        2,
        "ChatWorkGroupHeader",
        False,
        _String? (StringContainsQ[ "The answer is 4.

More." ]),
        True
    },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static-Pending-Tool-Call"
]

(* The static parts of the sidebar and the assistant window don't need the box of the streaming display, which it only
   gives when it's first shown, possibly after the first chunks (see activeAIAssistantDynamicModule). So the text isn't
   held back until then, and the response isn't stopped: *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, task, running, parts },
        task = SessionSubmit @ ScheduledTask[ Null, { 100 } ];
        withChat @ Block[ { $WorkspaceChat = True, Wolfram`Chatbook`Common`$lastTask = task },
            { cell, container } = createAssistantWindowOutput[ ];
            KeyDropFrom[ container, "DynamicBoxObject" ];
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] & /@
                StringPartition[ "<think>
Plan it.
</think>

Hello there, this is the answer.

More.", UpTo[ 6 ] ];
            running = MemberQ[ Tasks[ ], task ];
            parts = staticParts @ container
        ];
        Quiet @ TaskRemove @ task;
        { running, Count[ parts, Cell[ _, "ChatWorkGroup", ___ ], Infinity ], StringContainsQ[ container[ "DynamicContent" ], "<think>" ] }
    ], { } ],
    { True, 1, False },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static-Before-Display"
]

(* While a response with work groups streams in the sidebar or the assistant window, nothing is written into its cell,
   and the kernel makes no front end calls for it: the static parts are only appended to symbols that the display shows
   (see createStaticParts). Front end calls from the chunk handlers while the front end waited for the display left
   parts with a freed parent, and the front end crashed later. The text has no WL code, which is parsed by the front end
   when it's formatted (see stringToBoxes), and the cell isn't opened (see openChatCellOnce): *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, initial, calls = { }, stream, toolRun, parts },
        withChat @ Block[ { $WorkspaceChat = True },
            { cell, container } = createAssistantWindowOutput[ ];
            initial = NotebookRead @ cell;
            stream[ text_String ] := Scan[
                Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] &,
                StringPartition[ text, UpTo[ 6 ] ]
            ];
            (* A thought and a tool call, as the chunk handlers and toolEvaluation write them: *)
            toolRun[ id_String ] := (
                stream[ "<think>\nPlan it.\n</think>\n\n" <> StringDrop[ $toolCallText, StringLength[ "Let me check.\n\n" ] ] ];
                Wolfram`Chatbook`SendChat`Private`writePendingToolCallAsStatic[
                    container,
                    $inPlaceSettings,
                    cell,
                    Wolfram`Chatbook`Common`toolRequestParser,
                    None
                ];
                Wolfram`Chatbook`Common`$toolEvaluationResults[ id ] = $toolResponse;
                Wolfram`Chatbook`SendChat`Private`appendToolResult[ container, $inPlaceSettings, "4", id ];
                Wolfram`Chatbook`SendChat`Private`writeFinishedToolCall[ container, $inPlaceSettings ]
            );
            Internal`InheritedBlock[ { MathLink`CallFrontEnd },
                Unprotect @ MathLink`CallFrontEnd;
                PrependTo[
                    DownValues @ MathLink`CallFrontEnd,
                    HoldPattern @ MathLink`CallFrontEnd[ packet_, ___ ] :> Null /; (AppendTo[ calls, Head @ Unevaluated @ packet ]; False)
                ];
                stream[ "Let me check this for you.\n\n" ];
                toolRun[ "abc140" ];
                stream[ "The first answer is 4.\n\n" ];
                toolRun[ "abc141" ];
                stream[ "Both are 4.\n\nDone." ]
            ];
            parts = staticParts @ container
        ];
        {
            calls,
            NotebookRead @ cell === initial,
            (* The text before the first run, its group, the text between the runs, and the second group (the text after
               it is still streaming): *)
            Which[
                ! FreeQ[ #, Cell[ _, "ChatWorkGroup", ___ ] ], "Group",
                ! FreeQ[ #, s_String /; StringContainsQ[ s, "Let me check this" ] ], "Intro",
                ! FreeQ[ #, s_String /; StringContainsQ[ s, "The first answer is 4." ] ], "Text",
                True, #
            ] & /@ parts,
            Length @ container[ "WorkGroupStates" ]
        }
    ], { } ],
    { { }, True, { "Intro", "Group", "Text", "Group" }, 2 },
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static-No-Front-End-Calls"
]

(* If the streaming display is removed while the response streams (e.g. its window was closed), its Deinitialization
   marks the container, and the next static part stops the response, since nothing would show it: *)
VerificationTest[
    WithTestNotebook[ Module[ { container, cell, task },
        task = SessionSubmit @ ScheduledTask[ Null, { 100 } ];
        withChat @ Block[ { $WorkspaceChat = True, Wolfram`Chatbook`Common`$lastTask = task },
            { cell, container } = createAssistantWindowOutput[ ];
            container[ "OutputRemoved" ] = True;
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, cell, #, # ] & /@
                StringPartition[ "<think>
Plan it.
</think>

Hello there.", UpTo[ 6 ] ]
        ];
        MemberQ[ Tasks[ ], task ]
    ], { } ],
    False,
    SameTest -> MatchQ,
    TestID   -> "FrontEnd-Work-Group-Static-Output-Removed-Stops-Chat"
]

(* :!CodeAnalysis::EndBlock:: *)
