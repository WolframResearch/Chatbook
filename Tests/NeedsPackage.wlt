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
(*Aborts*)
(* An abort while the package is loading takes effect after it has finished loading: *)
VerificationTest[
    Module[ { loaded = False },
        Block[ { Needs = (Abort[ ]; loaded = True) & },
            { CheckAbort[ Wolfram`Chatbook`Common`needsPackage[ "NotLoaded`" ], "Aborted" ], loaded }
        ]
    ],
    { "Aborted", True },
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AbortLoading-GH#1171"
]

(* An abort during the check for a paclet update takes effect at once: *)
VerificationTest[
    Module[ { loaded = False },
        Block[ { FindFile = Abort[ ] &, Needs = (loaded = True) & },
            { CheckAbort[ Wolfram`Chatbook`Common`needsPackage[ "NotLoaded`" ], "Aborted" ], loaded }
        ]
    ],
    { "Aborted", False },
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AbortUpdateCheck-GH#1171"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Loaded Packages*)
(* This is called for every chat and most other Chatbook functions, so it must not do anything for a loaded package: *)
VerificationTest[
    Module[ { calls = 0 },
        Block[ { FindFile = calls++ &, Needs = calls++ & },
            Wolfram`Chatbook`Common`needsPackage[ "Wolfram`Chatbook`Common`" ]
        ];
        calls
    ],
    0,
    SameTest -> MatchQ,
    TestID   -> "NeedsPackage-AlreadyLoaded"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Aborted Package Loading*)
(* These tests abort loading the real packages. That needs a new kernel, since they are usually already loaded in this
   one, and that isn't possible in every test environment: *)
VerificationTest[
    $kernels = Quiet @ LaunchKernels[ 1 ];
    $newKernelAvailable = MatchQ[ $kernels, { _KernelObject } ],
    True|False,
    SameTest -> MatchQ,
    TestID   -> "NewKernel-Available"
]

(* Evaluates `eval` twice in the new kernel. The first time, it's aborted when the package creates a symbol in `context`.
   For the contexts below, that's after the package is added to $Packages and its symbols are cleared, but before
   anything is defined: *)
evaluateTwice // Attributes = { HoldRest };
evaluateTwice[ context_, eval_ ] := ParallelEvaluate[
    {
        Block[ { $NewSymbol = If[ #2 === context, Abort[ ] ] & }, CheckAbort[ eval, "Aborted" ] ],
        eval
    },
    First @ $kernels,
    DistributedContexts -> None
];

If[ $newKernelAvailable,
    VerificationTest[
        With[ { dir = PacletObject[ "Wolfram/Chatbook" ][ "Location" ] },
            ParallelEvaluate[
                PacletDirectoryLoad @ dir;
                Get[ "Wolfram`Chatbook`" ];
                PacletObject[ "Wolfram/Chatbook" ][ "Location" ] === dir,
                First @ $kernels,
                DistributedContexts -> None
            ]
        ],
        True,
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "NewKernel-LoadChatbook"
    ];

    VerificationTest[
        evaluateTwice[
            "ServiceFramework`PackageScope`",
            Wolfram`Chatbook`Common`setServiceCaller @ System`Private`HasAnyEvaluationsQ @ ServiceExecute
        ],
        { "Aborted", True },
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "AbortedLoading-ServiceFramework"
    ];

    VerificationTest[
        evaluateTwice[
            "SemanticSearch`PackageScope`",
            ToString @ Wolfram`Chatbook`PromptGenerators`VectorDatabases`Private`getSentenceBERTEmbeddingFunction[ ]
        ],
        { "Aborted", "SemanticSearch`SentenceBERTEmbedding" },
        SameTest       -> MatchQ,
        TimeConstraint -> 120,
        TestID         -> "AbortedLoading-SemanticSearch-GH#1171"
    ];

    CloseKernels @ $kernels
]

(* :!CodeAnalysis::EndBlock:: *)
