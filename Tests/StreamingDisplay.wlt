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

(* The streaming output display polls the chat container on a fixed interval. These tests cover the per-chat trigger
   that lets the chunk handlers refresh it immediately at key moments, and the check that skips reformatting (and
   scrolling) when the content has not changed since the last update. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*createDynamicTrigger*)
VerificationTest[
    Module[ { container, trigger },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;
        {
            trigger,
            container[ "DynamicTrigger" ] === trigger,
            ReleaseHold @ trigger
        }
    ],
    { HoldComplete[ _Symbol ], True, 0 },
    SameTest -> MatchQ,
    TestID   -> "CreateDynamicTrigger"
]

VerificationTest[
    Module[ { container1, container2, trigger1, trigger2 },
        container1 = <| "DynamicContent" -> None |>;
        container2 = <| "DynamicContent" -> None |>;
        trigger1 = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container1;
        trigger2 = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container2;
        trigger1 =!= trigger2
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "CreateDynamicTrigger-PerContainer"
]

VerificationTest[
    Module[ { container },
        Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container
    ],
    HoldComplete[ _Symbol ],
    SameTest -> MatchQ,
    TestID   -> "CreateDynamicTrigger-NoContainer"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*updateDynamicDisplay*)
VerificationTest[
    Module[ { container },
        container = <| "DynamicContent" -> "Hello", "FullContent" -> "Hello" |>;
        {
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container,
            container
        }
    ],
    { Null, <| "DynamicContent" -> "Hello", "FullContent" -> "Hello" |> },
    SameTest -> MatchQ,
    TestID   -> "UpdateDynamicDisplay-NoTrigger"
]

VerificationTest[
    Module[ { container, trigger, values },
        container = <| "DynamicContent" -> None, "FullContent" -> "" |>;
        trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;
        values = Table[
            container[ "DynamicContent" ] = content;
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
            ReleaseHold @ trigger,
            { content, { None, ProgressIndicator[ Appearance -> "Percolate" ], "", " \n\t " } }
        ];
        container[ "DynamicContent" ] = "Hello";
        Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
        { values, ReleaseHold @ trigger, TrueQ @ container[ "DynamicUpdatePending" ] }
    ],
    { { 0, 0, 0, 0 }, _Real, False },
    SameTest -> MatchQ,
    TestID   -> "UpdateDynamicDisplay-FirstVisibleText"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`SendChat`Private`$dynamicTriggerInterval = 0 },
        Module[ { container, trigger, first },
            container = <| "DynamicContent" -> "Hello", "FullContent" -> "Hello" |>;
            trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
            first = ReleaseHold @ trigger;
            (* More streamed text does not fire the trigger again, even without throttling: *)
            Do[
                container[ "DynamicContent" ] = container[ "DynamicContent" ] <> " world";
                Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container,
                { 5 }
            ];
            { NumberQ @ first, ReleaseHold @ trigger === first }
        ]
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "UpdateDynamicDisplay-NoPerChunkUpdates"
]

VerificationTest[
    Block[ { Wolfram`Chatbook`SendChat`Private`$dynamicTriggerInterval = Infinity },
        Module[ { container, trigger, first, throttled, fired },
            container = <| "DynamicContent" -> "Hello", "FullContent" -> "Hello" |>;
            trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;
            (* The first visible text is not throttled: *)
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
            first = ReleaseHold @ trigger;

            (* A request made before the throttle interval has passed stays pending: *)
            container[ "DynamicUpdatePending" ] = True;
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
            throttled = { ReleaseHold @ trigger === first, container[ "DynamicUpdatePending" ] };

            (* Once the interval has passed, the next chunk fires it: *)
            Wolfram`Chatbook`SendChat`Private`$dynamicTriggerInterval = 0;
            Pause[ 0.05 ]; (* AbsoluteTime has a coarse resolution on some systems *)
            Wolfram`Chatbook`SendChat`Private`updateDynamicDisplay @ container;
            fired = { ReleaseHold @ trigger > first, container[ "DynamicUpdatePending" ] };

            { throttled, fired }
        ]
    ],
    { { True, True }, { True, False } },
    SameTest -> MatchQ,
    TestID   -> "UpdateDynamicDisplay-Throttle"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*writeChunk0*)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$alwaysOpen             = False,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit = False
        },
        Module[ { container, trigger, values },
            container = <| "DynamicContent" -> None, "FullContent" -> ProgressIndicator[ Appearance -> "Percolate" ] |>;
            trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;
            values = Table[
                Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, chunk, chunk ];
                ReleaseHold @ trigger,
                { chunk, { "", "\n", "Hello", " world", "!" } }
            ];
            { values, container[ "DynamicContent" ], container[ "FullContent" ] }
        ]
    ],
    { { 0, 0, t_Real, t_Real, t_Real }, "Hello world!", "Hello world!" },
    SameTest -> MatchQ,
    TestID   -> "WriteChunk0-FirstVisibleText"
]

VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$alwaysOpen                       = False,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit           = True,
            Wolfram`Chatbook`SendChat`Private`$dynamicTriggerInterval = Infinity,
            Wolfram`Chatbook`SendChat`Private`writeDynamicChunkAsStatic
        },
        Module[ { container, trigger, written = { }, first, afterStatic, afterNext },
            Wolfram`Chatbook`SendChat`Private`writeDynamicChunkAsStatic[ static_, box_ ] := AppendTo[ written, static ];
            container = <| "DynamicContent" -> None, "FullContent" -> "", "DynamicBoxObject" -> None |>;
            trigger = Wolfram`Chatbook`SendChat`Private`createDynamicTrigger @ container;

            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, #, # ] & /@ {
                "Here is some code:\n\n",
                "```wl\n1 + 1\n"
            };
            first = ReleaseHold @ trigger;

            (* Completing the code block writes it as static content, which requests an update: *)
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, "```\n", "```\n" ];
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, "Done now", "Done now" ];
            afterStatic = { written, container[ "DynamicContent" ], ReleaseHold @ trigger === first, container[ "DynamicUpdatePending" ] };

            (* The pending update fires with the next chunk once the throttle interval has passed: *)
            Wolfram`Chatbook`SendChat`Private`$dynamicTriggerInterval = 0;
            Pause[ 0.05 ]; (* AbsoluteTime has a coarse resolution on some systems *)
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, ".", "." ];
            afterNext = { ReleaseHold @ trigger > first, container[ "DynamicUpdatePending" ] };

            { NumberQ @ first, afterStatic, afterNext }
        ]
    ],
    {
        True,
        (* The rest starts with the newline after the code block, as it does in the whole response: *)
        { { "Here is some code:\n\n```wl\n1 + 1\n```" }, "\nDone now", True, True },
        { True, False }
    },
    SameTest -> MatchQ,
    TestID   -> "WriteChunk0-StaticWrite"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*activeAIAssistantDynamicModule*)

(* Evaluates the Dynamics of a view of static parts (see staticPartsView) as the front end would, and gives their options
   and what they show: *)
walkStaticParts[ (Dynamic|DynamicBox)[ body_, opts___ ] ] := Prepend[ walkStaticParts @ body, { opts } ];
walkStaticParts[ RawBoxes[ boxes_ ] ] := walkStaticParts @ boxes;
walkStaticParts[ RowBox[ { parts___, box_DynamicBox } ] ] := Join[ { parts }, walkStaticParts @ box ];
walkStaticParts[ other_ ] := { other };

(* Extracts the held body and options of the Dynamic of the streaming text (the tail) in the streaming display. It's the
   Dynamic that polls, shown after the static parts (see activeTailDynamic): *)
activeDynamic[ display_ ] := First @ Cases[
    display,
    Verbatim[ Dynamic ][ body_, opts___, UpdateInterval -> u_ ] :> { HoldComplete @ body, { opts, UpdateInterval -> u } },
    Infinity
];

(* Makes a display of the given content in a new container, and gives the held body of its tail, with the given
   function to scroll to the end (see createDisplayState): *)
SetAttributes[ newDisplay, HoldFirst ];
newDisplay[ container_Symbol, content_, scroll_ ] := Module[ { body },
    container = <| "DynamicContent" -> content, "FullContent" -> content, "UUID" -> "test" |>;
    body = First @ activeDynamic @ Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[
        container,
        <| |>,
        None,
        #1 &,
        True
    ];
    Replace[ container[ "DisplayState" ], HoldComplete[ _, _, _, scrollToEnd_Symbol ] :> (scrollToEnd = scroll) ];
    body
];

(* The DynamicModule of the display must not contain Dynamics, since the front end initializes a DynamicModule again
   for each kernel that evaluates a Dynamic in it (see activeAIAssistantDynamicModule). The only other DynamicModule is
   the one around the tail, which has no Initialization or Deinitialization (see activeTailDynamic): *)
VerificationTest[
    Module[ { container, display },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        display = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, <| |>, None, #1 &, True ];
        Replace[
            ToBoxes @ display,
            GridBox[ { { dm_DynamicModuleBox, view_ } }, ___ ] :> {
                MemberQ[ dm, BoxID -> "DynamicTextDisplay" ],
                FreeQ[ dm, Dynamic | DynamicBox ],
                Head @ view,
                Cases[ view, Verbatim[ DynamicModule ][ ___, (Initialization|Deinitialization) :> _, ___ ], Infinity ],
                (* The tail is in both branches of the Dynamic of a link (see staticPartsView): *)
                Length @ Union @ Cases[ view, _DynamicModule | _DynamicModuleBox, Infinity ]
            }
        ]
    ],
    { True, True, DynamicBox, { }, 1 },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-Layout"
]

VerificationTest[
    Module[ { container, display, body, opts },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        display = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, <| |>, None, #1 &, True ];
        { body, opts } = activeDynamic @ display;
        {
            opts,
            container[ "DynamicTrigger" ],
            Union @ Cases[ display, Verbatim[ DynamicModule ][ { HoldPattern[ o_Symbol = False ] }, ___ ] :> HoldComplete @ o, Infinity ]
        }
    ],
    (* The second tracked symbol opens a tool call whose arguments are streaming (see withStreamingToolCallState). The
       front end toggles it, so it's a variable of the DynamicModule around the tail (see activeTailDynamic): *)
    {
        { TrackedSymbols :> { t_Symbol, o_Symbol }, UpdateInterval -> 0.5 },
        HoldComplete[ t_Symbol ],
        { HoldComplete[ o_Symbol ] }
    },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-TracksTrigger"
]

(* The tail of a response with work groups doesn't show its tool calls, so it has no DynamicModule for their open state,
   which the front end would make again after each static part (see activeTailDynamic): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$headlessChat = False },
        Map[
            Function[ settings,
                Module[ { container, display },
                    container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
                    display = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, settings, None, #1 &, True ];
                    {
                        Length @ Union @ Cases[ display, _DynamicModule, Infinity ],
                        activeDynamic[ display ][[ 2, 1 ]]
                    }
                ]
            ],
            {
                <| "AutoFormat" -> True |>,
                <| "AutoFormat" -> True, "StreamingOutputMethod" -> "FullDynamic" |>,
                <| "AutoFormat" -> False |>
            }
        ]
    ],
    {
        { 0, TrackedSymbols :> { _Symbol, None } },
        { 1, TrackedSymbols :> { _Symbol, Except[ None, _Symbol ] } },
        { 1, TrackedSymbols :> { _Symbol, Except[ None, _Symbol ] } }
    },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-No-Tool-Call-State-With-Work-Groups"
]

(* The display state must be local to each output cell: *)
VerificationTest[
    Module[ { container1, container2 },
        container1 = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test1" |>;
        container2 = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test2" |>;
        Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container1, <| |>, None, #1 &, True ];
        Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container2, <| |>, None, #1 &, True ];
        Intersection @@ Map[ List @@ (HoldComplete /@ #) &, { container1[ "DisplayState" ], container2[ "DisplayState" ] } ]
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-LocalState"
]

VerificationTest[
    Module[ { container, body, calls = 0, scrolls = 0, tick },
        body = newDisplay[ container, None, (scrolls++) & ];
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay =
                    Function[ Null, calls++; { "Formatted", #1[ "DynamicContent" ] }, HoldFirst ]
            },
            (* Evaluates the Dynamic once and returns its output with the running format and scroll counts: *)
            tick = Function[ { ReleaseHold @ body, calls, scrolls } ];
            {
                (* Waiting for content: *)
                tick[ ],
                tick[ ],
                tick[ ],
                (* Streaming: *)
                container[ "DynamicContent" ] = "Hello";
                tick[ ],
                tick[ ],
                tick[ ],
                container[ "DynamicContent" ] = "Hello world";
                tick[ ],
                tick[ ],
                (* Finished: *)
                container[ "FinishedCell" ] = Cell[ "Hello world" ];
                tick[ ]
            }
        ]
    ],
    {
        (* Each change is formatted and scrolled once, scrolled once more on the next tick, and then left alone: *)
        { { "Formatted", None }, 1, 1 },
        { { "Formatted", None }, 1, 2 },
        { { "Formatted", None }, 1, 2 },
        { { "Formatted", "Hello" }, 2, 3 },
        { { "Formatted", "Hello" }, 2, 4 },
        { { "Formatted", "Hello" }, 2, 4 },
        { { "Formatted", "Hello world" }, 3, 5 },
        { { "Formatted", "Hello world" }, 3, 6 },
        (* Once the response is finished, the last display stays until the cell is rewritten: *)
        { { "Formatted", "Hello world" }, 3, 6 }
    },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-UnchangedContent"
]

VerificationTest[
    Module[ { container, body, calls = 0 },
        body = newDisplay[ container, "Hello", Null & ];
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay =
                    Function[ Null, calls++; Failure[ "Test", <| |> ], HoldFirst ]
            },
            (* Failed formatting is not cached, so it is retried on the next update: *)
            Do[ ReleaseHold @ body, { 3 } ];
            calls
        ]
    ],
    3,
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-FailureNotCached"
]

(* A Dynamic only updates for a tracked symbol that it reads, so every update must read the trigger: *)
VerificationTest[
    Module[ { container, body, reads = 0 },
        body = newDisplay[ container, "Hello", Null & ];
        Replace[
            container[ "DynamicTrigger" ],
            HoldComplete[ trigger_Symbol ] :> Block[
                {
                    trigger,
                    Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay = Function[ Null, "Formatted", HoldFirst ]
                },
                trigger := reads++;
                (* The first update formats the content, and the others find it unchanged: *)
                Do[ ReleaseHold @ body, { 3 } ];
                reads
            ]
        ]
    ],
    3,
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-ReadsTrigger"
]

(* After the kernel is quit, the display shows nothing, and its output cell (the parent of the cell of the display in the
   sidebar and the assistant window) is deleted after the Dynamic is evaluated: *)
VerificationTest[
    Module[ { container, body, calls = 0, submitted = { } },
        body = newDisplay[ container, "Hello", Null & ];
        Block[
            {
                $SessionID     = $SessionID + 1,
                EvaluationCell = CellObject[ "Display" ] &,
                ParentCell     = CellObject[ "Output" ] &,
                SessionSubmit  = Function[ e, AppendTo[ submitted, HoldComplete @ e ], HoldAll ],
                Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay = Function[ Null, calls++; "Formatted", HoldFirst ]
            },
            { ReleaseHold @ body, calls, submitted }
        ]
    ],
    { "", 0, { HoldComplete[ NotebookDelete[ CellObject[ "Output" ] ] ] } },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-KernelQuit"
]

(* The display shows the static parts in order, and then the tail. Each chunk and link of the parts has a Dynamic that
   only tracks its own symbol (so it costs nothing while idle), a new part only changes the last link, and the parts are
   released after the response (see clearStreamingSymbols): *)
VerificationTest[
    Module[ { container, view, values, before, symbols, shown },
        container = <| |>;
        view = Wolfram`Chatbook`SendChat`Private`staticPartsView[
            Wolfram`Chatbook`SendChat`Private`createStaticParts @ container,
            "Tail"
        ];
        values[ ] := Replace[ container[ "StaticParts", "Symbols" ], HoldComplete[ s_Symbol ] :> s, { 1 } ];
        Wolfram`Chatbook`SendChat`Private`appendStaticPart[ container, { "Part 1", "\n" } ];
        Wolfram`Chatbook`SendChat`Private`appendStaticPart[ container, { "Part 2", "\n" } ];
        before = values[ ];
        Wolfram`Chatbook`SendChat`Private`appendStaticPart[ container, { "Part 3", "\n" } ];
        symbols = container[ "StaticParts", "Symbols" ];
        shown = walkStaticParts @ view;
        {
            DeleteCases[ shown, _List ],
            Cases[ shown, _List ],
            (* Each Dynamic tracks the symbol of its own chunk or link: *)
            Cases[ shown, { TrackedSymbols :> { s_Symbol } } :> HoldComplete @ s ] === symbols,
            { Take[ values[ ], 3 ] === Take[ before, 3 ], before[[ 4 ]], values[ ][[ 4 ]] },
            Wolfram`Chatbook`SendChat`Private`clearStreamingSymbols @ container;
            walkStaticParts @ view
        }
    ],
    {
        { "Part 1", "\n", "Part 2", "\n", "Part 3", "\n", "\"Tail\"" },
        { Repeated[ { TrackedSymbols :> { _Symbol } }, { 5 } ] },
        True,
        { True, None, { { "Part 3", "\n" }, HoldComplete[ _Symbol ] } },
        { { TrackedSymbols :> { _Symbol } }, { TrackedSymbols :> { _Symbol } }, "Tail" }
    },
    SameTest -> MatchQ,
    TestID   -> "StaticParts-View"
]

(* A full chunk shows all of its parts in one row, followed by the next chunk, so the parts are never nested deeper than
   the number of chunks plus the size of a chunk: the front end crashes when they're a few hundred boxes deep (see
   createStaticParts): *)
VerificationTest[
    Block[ { Wolfram`Chatbook`SendChat`Private`$staticPartsChunkSize = 3 },
        Module[ { container, view, shown },
            container = <| |>;
            view = Wolfram`Chatbook`SendChat`Private`staticPartsView[
                Wolfram`Chatbook`SendChat`Private`createStaticParts @ container,
                "Tail"
            ];
            Do[ Wolfram`Chatbook`SendChat`Private`appendStaticPart[ container, { "Part " <> ToString @ i, "\n" } ], { i, 7 } ];
            shown = walkStaticParts @ view;
            { DeleteCases[ shown, _List ], Count[ shown, _List ] }
        ]
    ],
    {
        Join[ Flatten @ Table[ { "Part " <> ToString @ i, "\n" }, { i, 7 } ], { "\"Tail\"" } ],
        (* The first two chunks, the third one, which is in progress, and its two links: *)
        5
    },
    SameTest -> MatchQ,
    TestID   -> "StaticParts-Chunks"
]

(* A full chunk sends its parts to the front end again, which makes their groups again: the groups that were open
   stay open (see keepStreamingGroupsOpen): *)
VerificationTest[
    Module[ { open, closed, boxes },
        open   = Wolfram`Chatbook`SendChat`Private`createWorkGroupState @ TemplateBox[ { }, "Header" ];
        closed = Wolfram`Chatbook`SendChat`Private`createWorkGroupState @ TemplateBox[ { }, "Header" ];
        (* As the group's content Dynamic does when the group is open (see workGroupDynamicCell): *)
        Replace[ open, HoldComplete[ _, _, o_Symbol ] :> (o = True) ];
        boxes = Wolfram`Chatbook`SendChat`Private`keepStreamingGroupsOpen @ {
            Cell[ TextData @ { Wolfram`Chatbook`SendChat`Private`workGroupDynamicCell @ open }, "ChatOutput" ],
            "\n",
            Cell[ TextData @ { Wolfram`Chatbook`SendChat`Private`workGroupDynamicCell @ closed }, "ChatOutput" ],
            "\n"
        };
        MatchQ[ Cell[ ___, TaggingRules -> KeyValuePattern[ "WorkGroupOpen" -> True ], ___ ] ] /@
            Cases[ boxes, Cell[ _, "ChatWorkGroup", ___ ], Infinity ]
    ],
    { True, False },
    SameTest -> MatchQ,
    TestID   -> "StaticParts-Chunks-Keep-Groups-Open"
]

(* The front end also makes the display again while the response streams (e.g. when the stylesheet changes), and the
   Deinitialization of the old display can come after the Initialization of the new one. Only the removal of the
   display that the container has stops the response (see activeAIAssistantDynamicModule): *)
VerificationTest[
    Module[ { container, dm, init, deinit, run, removedQ, newBox },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, <| |>, None, #1 &, True ];
        init   = First @ Cases[ dm, (Initialization   :> i_) :> HoldComplete @ i, Infinity ];
        deinit = First @ Cases[ dm, (Deinitialization :> d_) :> HoldComplete @ d, Infinity ];
        (* Runs the code with the DynamicModule's variable for its box replaced: *)
        run[ code_, box_ ] := ReleaseHold @ ReplaceAll[
            code,
            s_Symbol /; StringStartsQ[ SymbolName @ Unevaluated @ s, "dmBox" ] :> box
        ];
        removedQ[ current_, box_ ] := (
            container[ "DynamicBoxObject" ] = current;
            container[ "OutputRemoved"    ] = False;
            run[ deinit, box ];
            container[ "OutputRemoved" ]
        );
        {
            (* The Deinitialization of the old display comes after the Initialization of the new one: *)
            removedQ[ "box 1", "box 1" ],
            removedQ[ "box 2", "box 1" ],
            (* The Deinitialization of the old display comes first: *)
            {
                removedQ[ "box 1", "box 1" ],
                Block[ { EvaluationBox = "box 2" & }, run[ init, newBox ] ];
                container[ "OutputRemoved" ],
                container[ "DynamicBoxObject" ]
            }
        }
    ],
    { True, False, { True, False, "box 2" } },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-Deinitialization-Removes-Output"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*activeAIAssistantCell*)

(* The active dingbat is only for chat outputs in notebooks. The ChatOutput styles of the assistant window and the
   sidebar have no dingbat, and an explicit CellDingbat option would override them. The outputs here aren't written in
   place (see InPlaceChatOutput.wlt), since that's only for notebooks: *)
VerificationTest[
    Function[ { workspace, sidebar },
        Block[
            {
                $WorkspaceChat                          = workspace,
                $SidebarChat                            = sidebar,
                $AutomaticAssistance                    = False,
                Wolfram`Chatbook`Common`$cloudNotebooks = False
            },
            Module[ { container, cell },
                container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
                Count[
                    Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
                        container,
                        <| "AutoFormat" -> False, "CellObject" :> cell, "Task" :> None |>,
                        { }
                    ],
                    CellDingbat -> _,
                    { 1 }
                ]
            ]
        ]
    ] @@@ { { True, False }, { False, True }, { False, False } },
    { 0, 0, 1 },
    SameTest -> MatchQ,
    TestID   -> "ActiveCell-Dingbat-GH#2043"
]

(* :!CodeAnalysis::EndBlock:: *)
