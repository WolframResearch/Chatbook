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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Chat Events*)

(* The handlers of a chat request must not run as asynchronous evaluations, since the front end crashes when those write
   to a cell that it's formatting (see queueChatEvents). `$CurrentTask` is a TaskObject in an asynchronous evaluation. *)
VerificationTest[
    (* Waits for a task that has the given handlers as a chat does, where `$handled` gets an entry for each event: *)
    waitForTestTask[ handler_, settings_: <| |> ] :=
        Block[
            {
                Wolfram`Chatbook`Common`$chatEvents         = { },
                Wolfram`Chatbook`Common`$chatStopRequested  = False,
                Wolfram`Chatbook`Common`$nextTaskEvaluation = None,
                Wolfram`Chatbook`Common`$lastTask           = None,
                $handled                                    = { }
            },
            Wolfram`Chatbook`Common`$lastTask = SessionSubmit[
                ScheduledTask[ Null, { 0.05, 3 } ],
                HandlerFunctions -> Wolfram`Chatbook`SendChat`Private`queueChatEvents[
                    settings,
                    <| "ResultReceived" -> handler, "TaskFinished" -> handler |>
                ],
                HandlerFunctionsKeys -> { "EventName" }
            ];
            Wolfram`Chatbook`Common`waitForLastTask[ <| |> ];
            $handled
        ];

    recordEvent[ as_ ] := AppendTo[ $handled, { as[ "EventName" ], MatchQ[ $CurrentTask, _TaskObject ] } ];
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

VerificationTest[
    waitForTestTask @ recordEvent,
    { { "ResultReceived", False }, { "ResultReceived", False }, { "ResultReceived", False }, { "TaskFinished", False } },
    SameTest -> MatchQ,
    TestID   -> "Chat-Events-Run-In-Chat-Evaluation"
]

(* After the task is removed (e.g. by a stop button), the events that are still queued are dropped: *)
VerificationTest[
    waitForTestTask @ Function[
        recordEvent @ #;
        Pause[ 0.3 ];
        Wolfram`Chatbook`Common`removeTask @ Wolfram`Chatbook`Common`$lastTask
    ],
    { { "ResultReceived", False } },
    SameTest -> MatchQ,
    TestID   -> "Chat-Events-Dropped-After-Stop"
]

(* The same when the request fails, whose first event writes the error to the output: *)
VerificationTest[
    waitForTestTask @ Function[
        recordEvent @ #;
        Pause[ 0.3 ];
        Wolfram`Chatbook`Common`catchAlways @ Wolfram`Chatbook`Common`throwFailureToChatOutput[
            Wolfram`Chatbook`Common`$lastTask,
            None,
            Failure[ "Test", <| |> ]
        ]
    ],
    { { "ResultReceived", False } },
    SameTest -> MatchQ,
    TestID   -> "Chat-Events-Dropped-After-Failure"
]

(* If the evaluation is aborted while the request is running, the queue is gone and the handlers run directly: *)
VerificationTest[
    Module[ { handled = { }, handlers },
        handlers = Block[ { Wolfram`Chatbook`Common`$chatEvents = { } },
            Wolfram`Chatbook`SendChat`Private`queueChatEvents[ <| |>, <| "TaskFinished" -> Function[ AppendTo[ handled, # ] ] |> ]
        ];
        handlers[ "TaskFinished" ][ "event" ];
        handled
    ],
    { "event" },
    SameTest -> MatchQ,
    TestID   -> "Chat-Events-Without-Waiting-Evaluation"
]

(* The events are only queued if an evaluation waits for the response, which makes the queue (see newChatEvents). That's
   not the case for ChatbookAction["Send"] and auto-assist chats, and a synchronous request has no task: *)
VerificationTest[
    Function[
        { queue, autoAssist, settings },
        Block[ { Wolfram`Chatbook`Common`$chatEvents = queue, $AutomaticAssistance = autoAssist },
            Wolfram`Chatbook`SendChat`Private`queueChatEvents[ settings, <| "TaskFinished" -> f |> ] === <| "TaskFinished" -> f |>
        ]
    ] @@@ {
        { { }  , False, <| |> },
        { None , False, <| |> },
        { { }  , True , <| |> },
        { { }  , False, <| "ForceSynchronous" -> True |> }
    },
    { False, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "Chat-Events-Queued-Only-For-Waiting-Evaluation"
]

(* :!CodeAnalysis::EndBlock:: *)
