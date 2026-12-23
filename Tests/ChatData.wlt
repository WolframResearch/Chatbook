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
(*Definitions*)

(* Evaluates eval with no stored chat data, room for three records, and the front end replaced by stubs. `cell[ rules ]`
   is an output cell with the given tagging rules, and a message for the user ends the evaluation: *)
VerificationTest[
    SetAttributes[ withChatData, HoldFirst ];
    withChatData[ eval_ ] := Block[
        {
            Wolfram`Chatbook`ChatData`Private`$chatDataRecords    = <| |>,
            Wolfram`Chatbook`ChatData`Private`$maxChatDataRecords = 3,
            Wolfram`Chatbook`Common`throwMessageDialog            = Function[ Throw[ { "Dialog", # }, withChatData ] ],
            CurrentValue                                          = currentTaggingRule
        },
        Catch[ eval, withChatData ]
    ];
    cell[ rules_ ] := CellObject[ "test", rules ];
    currentTaggingRule[ CellObject[ _, rules_ ], { TaggingRules, key_ } ] := Lookup[ rules, key, Inherited ];
    storedCell[ data_ ] := cell @ <| "ChatDataID" -> Wolfram`Chatbook`Common`storeChatData @ data |>;
    legacyCell[ data_ ] := cell @ <| "ChatData" -> BaseEncode @ BinarySerialize @ data |>;
    ,
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Stored Chat Data*)
VerificationTest[
    withChatData @ With[ { output = storedCell @ <| "Data" -> 1 |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Wolfram`Chatbook`Common`getChatData @ output }
    ],
    { True, <| "Data" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Stored-GH#2138"
]

(* The least recently used data is dropped when there's no more room: *)
VerificationTest[
    withChatData @ Module[ { outputs },
        outputs = Table[ storedCell @ <| "Data" -> i |>, { i, 3 } ];
        Wolfram`Chatbook`Common`getChatData @ First @ outputs;
        AppendTo[ outputs, storedCell @ <| "Data" -> 4 |> ];
        Wolfram`Chatbook`Common`chatDataQ /@ outputs
    ],
    { True, False, True, True },
    SameTest -> MatchQ,
    TestID   -> "Least-Recently-Used-Dropped-GH#2138"
]

(* The data isn't available after a kernel restart: *)
VerificationTest[
    withChatData @ With[ { output = cell @ <| "ChatDataID" -> "from-an-earlier-session" |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Catch[ Wolfram`Chatbook`Common`getChatData @ output, withChatData ] }
    ],
    { False, { "Dialog", "ChatObjectNotAvailable" } },
    SameTest -> MatchQ,
    TestID   -> "No-Longer-Available-GH#2138"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Other Cells*)

(* Cells written by earlier versions have the data itself: *)
VerificationTest[
    withChatData @ With[ { output = legacyCell @ <| "Data" -> 1 |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Wolfram`Chatbook`Common`getChatData @ output }
    ],
    { True, <| "Data" -> 1 |> },
    SameTest -> MatchQ,
    TestID   -> "Written-By-Earlier-Version-GH#2138"
]

(* Cells that were restored from the chat history never have data: *)
VerificationTest[
    withChatData @ With[ { output = cell @ <| |> },
        { Wolfram`Chatbook`Common`chatDataQ @ output, Catch[ Wolfram`Chatbook`Common`getChatData @ output, withChatData ] }
    ],
    { False, { "Dialog", "ChatObjectNotAvailable" } },
    SameTest -> MatchQ,
    TestID   -> "No-Chat-Data"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Output Menu*)

(* "Copy ChatObject" is only in the menu of outputs that have chat data: *)
VerificationTest[
    withChatData @ Block[
        {
            Wolfram`Chatbook`Common`parentCell = Identity,
            AttachCell = Function[ First @ Cases[ #2, TemplateBox[ _, name_ ] :> name, { 0, Infinity } ] ]
        },
        Wolfram`Chatbook`Actions`Private`openChatOutputMenu /@ {
            storedCell @ <| "Data" -> 1 |>,
            cell @ <| "ChatDataID" -> "from-an-earlier-session" |>
        }
    ],
    { "ChatOutputMenu", "ChatOutputMenuNoChatObject" },
    SameTest -> MatchQ,
    TestID   -> "Output-Menu-GH#2138"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Feedback Buttons*)

(* The feedback buttons' check has to be a displayed Dynamic. As the selector of a PaneSelector, its TrackedSymbols would be
   ignored, so it would run again after every Chatbook call, and the checks of two outputs would trigger each other
   endlessly: *)
VerificationTest[
    Count[
        Import[ FileNameJoin @ { ParentDirectory @ DirectoryName @ $TestFileName, "FrontEnd", "StyleSheets", "Chatbook.nb" }, "NB" ],
        DynamicBox[ check_ /; ! FreeQ[ Unevaluated @ check, "ChatDataQ" ], ___, TrackedSymbols :> { }, ___ ],
        Infinity
    ],
    1,
    SameTest -> MatchQ,
    TestID   -> "Feedback-Buttons-Check-Once-GH#2138"
]

(* :!CodeAnalysis::EndBlock:: *)
