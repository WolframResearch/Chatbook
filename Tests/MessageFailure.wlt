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
(*messageFailure*)
VerificationTest[
    Wolfram`Chatbook`Common`messageFailure[ "InvalidArguments", f, HoldForm @ f[ 1 + 1 ] ],
    Failure[
        "Chatbook::InvalidArguments",
        <| "MessageTemplate" :> Chatbook::InvalidArguments, "MessageParameters" :> { f, HoldForm @ f[ 1 + 1 ] } |>
    ],
    { Chatbook::InvalidArguments },
    TestID -> "MessageFailure-Message-And-Failure"
]

(* The message and the failure belong to the public function that failed: *)
VerificationTest[
    CurrentChatSettings[ 1, 2, 3 ],
    Failure[
        "CurrentChatSettings::InvalidArguments",
        KeyValuePattern[ "MessageParameters" :> { CurrentChatSettings, HoldForm @ CurrentChatSettings[ 1, 2, 3 ] } ]
    ],
    { CurrentChatSettings::InvalidArguments },
    SameTest -> MatchQ,
    TestID   -> "MessageFailure-Public-Function"
]

(* :!CodeAnalysis::EndBlock:: *)
