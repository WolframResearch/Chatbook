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

(* The display gives the box that static parts are written before when it's first shown. The closed output of automatic
   assistance may never be, so the text is only collected until then: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Common`$alwaysOpen             = False,
            Wolfram`Chatbook`SendChat`Private`$dynamicSplit = True,
            Wolfram`Chatbook`SendChat`Private`openChatCell  = Function[ Null ],
            $AutomaticAssistance                            = True
        },
        Module[ { container, text },
            container = <| "DynamicContent" -> None, "FullContent" -> "" |>;
            text = "Try this:\n\n```wl\n1 + 1\n```\n\nThat gives two.";
            Wolfram`Chatbook`SendChat`Private`writeChunk0[ Dynamic @ container, None, #, # ] & /@ StringPartition[ text, UpTo[ 6 ] ];
            { container[ "DynamicContent" ], container[ "FullContent" ] } === { text, text }
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "WriteChunk0-Collects-Until-Displayed"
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
            container = <| "DynamicContent" -> None, "FullContent" -> "", "DynamicBoxObject" -> BoxObject[ FrontEndObject[ ], 1 ] |>;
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

(* Extracts the held body and options of the "Active" Dynamic in the streaming output DynamicModule: *)
activeDynamic[ dm_ ] := First @ Cases[
    dm,
    ("Active" -> Verbatim[ Dynamic ][ body_, opts___ ]) :> { HoldComplete @ body, { opts } },
    Infinity
];

VerificationTest[
    Module[ { container, dm, body, opts },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, None, #1 &, True ];
        { body, opts } = activeDynamic @ dm;
        { Head @ dm, opts, container[ "DynamicTrigger" ] }
    ],
    (* The second tracked symbol opens a tool call whose arguments are streaming (see withStreamingToolCallState): *)
    {
        DynamicModule,
        { TrackedSymbols :> { t_Symbol, o_Symbol /; StringStartsQ[ SymbolName @ Unevaluated @ o, "toolCallOpen" ] }, UpdateInterval -> 0.5 },
        HoldComplete[ t_Symbol ]
    },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-TracksTrigger"
]

(* The display state must be local to each output cell: *)
VerificationTest[
    Module[ { container, dm },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, None, #1 &, True ];
        Replace[
            dm,
            Verbatim[ DynamicModule ][ { vars___ }, ___ ] :>
                Cases[ HoldComplete @ vars, HoldPattern[ s_Symbol = _ ] | s_Symbol :> SymbolName @ Unevaluated @ s ]
        ]
    ],
    _List? (SubsetQ[ #, { "cachedDynamicOutput", "displayedContentHash", "scrollPending", "toolCallOpen" } ] &),
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-LocalVariables"
]

VerificationTest[
    Module[ { container, dm, body, opts, calls = 0, scrolls = 0, tick, results },
        container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test", "ScrollFunction" -> Function[ scrolls++ ] |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, None, #1 &, True ];
        { body, opts } = activeDynamic @ dm;
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`cachedDynamicOutput,
                Wolfram`Chatbook`SendChat`Private`displayedContentHash = None,
                Wolfram`Chatbook`SendChat`Private`scrollPending        = False,
                Wolfram`Chatbook`SendChat`Private`finishedSignal       = False,
                Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay   = Function[ Null, calls++; { "Formatted", #1[ "DynamicContent" ] }, HoldFirst ]
            },
            (* Evaluates the Dynamic once and returns its output with the running format and scroll counts: *)
            tick = Function[ { ReleaseHold @ body, calls, scrolls } ];
            results = {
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
            };
            { results, Wolfram`Chatbook`SendChat`Private`finishedSignal }
        ]
    ],
    {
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
            { { "Formatted", "Hello world" }, 3, 6 }
        },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ActiveDynamic-UnchangedContent"
]

VerificationTest[
    Module[ { container, dm, body, opts, calls = 0 },
        container = <| "DynamicContent" -> "Hello", "FullContent" -> "Hello", "UUID" -> "test" |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, None, #1 &, True ];
        { body, opts } = activeDynamic @ dm;
        Block[
            {
                Wolfram`Chatbook`SendChat`Private`cachedDynamicOutput,
                Wolfram`Chatbook`SendChat`Private`displayedContentHash = None,
                Wolfram`Chatbook`SendChat`Private`scrollPending        = False,
                Wolfram`Chatbook`SendChat`Private`finishedSignal       = False,
                Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay   = Function[ Null, calls++; Failure[ "Test", <| |> ], HoldFirst ]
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
    Module[ { container, dm, body, opts, reads = 0 },
        container = <| "DynamicContent" -> "Hello", "FullContent" -> "Hello", "UUID" -> "test" |>;
        dm = Wolfram`Chatbook`SendChat`Private`activeAIAssistantDynamicModule[ container, None, #1 &, True ];
        { body, opts } = activeDynamic @ dm;
        Replace[
            container[ "DynamicTrigger" ],
            HoldComplete[ trigger_Symbol ] :> Block[
                {
                    trigger,
                    Wolfram`Chatbook`SendChat`Private`cachedDynamicOutput,
                    Wolfram`Chatbook`SendChat`Private`displayedContentHash = None,
                    Wolfram`Chatbook`SendChat`Private`scrollPending        = False,
                    Wolfram`Chatbook`SendChat`Private`finishedSignal       = False,
                    Wolfram`Chatbook`SendChat`Private`dynamicTextDisplay   = Function[ Null, "Formatted", HoldFirst ]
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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Sidebar Scrolling*)

(* The front end reads the scroll position each time it formats or draws the sidebar, which must not evaluate anything in
   the kernel, since each write to a chat output waits for that. The chat scrolls it with the same variable: *)
VerificationTest[
    Module[ { cell, position, rules },
        cell = Block[ { Cells = { CellObject[ "Docked" ], CellObject[ "Input" ] } & },
            Wolfram`Chatbook`Common`makeSidebarChatScrollingCell[ NotebookObject[ "Test" ], CellObject[ "Sidebar" ], { } ]
        ];
        position = FirstCase[ cell, HoldPattern[ ScrollPosition -> Dynamic[ sym_, _ ] ] :> sym, None, Infinity ];
        rules    = FirstCase[ cell, HoldPattern[ TaggingRules -> as_ ] :> as, <| |>, Infinity ];
        { Context @@ { position }, rules[ "ScrollPositionSymbol" ] === position }
    ],
    { "FEPrivate`", True },
    SameTest -> MatchQ,
    TestID   -> "Sidebar-ScrollPosition-In-FrontEnd"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*activeAIAssistantCell*)

(* The active dingbat is only for chat outputs in notebooks. The ChatOutput styles of the assistant window and the
   sidebar have no dingbat, and an explicit CellDingbat option would override them. Outputs that aren't formatted aren't
   written in place (see InPlaceChatOutput.wlt): *)
VerificationTest[
    Function[ { workspace, sidebar, format },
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
                        <| "AutoFormat" -> format, "CellObject" :> cell, "Task" :> None |>,
                        { }
                    ],
                    CellDingbat -> _,
                    { 1 }
                ]
            ]
        ]
    ] @@@ {
        { True , False, False },
        { False, True , False },
        { False, False, False },
        { True , False, True  },
        { False, True , True  },
        { False, False, True  }
    },
    { 0, 0, 1, 0, 0, 1 },
    SameTest -> MatchQ,
    TestID   -> "ActiveCell-Dingbat-GH#2043"
]

(* The active cell only has the settings that StopChat needs to find its chat, since the front end is slow with large tagging
   rules, and its container isn't a copy. The three cells are for cloud notebooks, outputs that are written in place, and
   other outputs: *)
VerificationTest[
    Function[ { cloud, format },
        Block[
            {
                $WorkspaceChat                          = False,
                $SidebarChat                            = True,
                $AutomaticAssistance                    = False,
                Wolfram`Chatbook`Common`$cloudNotebooks = cloud
            },
            Module[ { container, cell, task },
                container = <| "DynamicContent" -> None, "FullContent" -> "", "UUID" -> "test" |>;
                Cases[
                    Wolfram`Chatbook`SendChat`Private`activeAIAssistantCell[
                        container,
                        <|
                            Wolfram`Chatbook`Common`$defaultChatSettings,
                            "AutoFormat" -> format,
                            "Data"       -> <| "Messages" -> { <| "Role" -> "User", "Content" -> "Hello" |> } |>,
                            "Container"  :> container,
                            "CellObject" :> cell,
                            "Task"       :> task
                        |>,
                        { }
                    ],
                    (TaggingRules -> rules_) :> (
                        container[ "FullContent" ] = "Later text";
                        { Map[ Keys, rules ], rules[ "ChatNotebookSettings" ][ "Container" ][ "FullContent" ] }
                    ),
                    { 1 }
                ]
            ]
        ]
    ] @@@ { { True, True }, { False, True }, { False, False } },
    ConstantArray[
        { { <| "ChatNotebookSettings" -> { "CellObject", "Container", "Task" } |>, "Later text" } },
        3
    ],
    SameTest -> SameQ,
    TestID   -> "ActiveCell-Settings-GH#2138"
]

(* :!CodeAnalysis::EndBlock:: *)
