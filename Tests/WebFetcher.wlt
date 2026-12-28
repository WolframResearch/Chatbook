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

(* Nothing listens on this port, so the connection is refused at once: *)
$unreachableURL = "http://127.0.0.1:1/";

$$unreachableResult = KeyValuePattern @ {
    "Result" -> Failure[ "WebFetchFailed", _ ],
    "String" -> _String? (StringContainsQ[ "Could not retrieve content from " <> $unreachableURL ])
};

(* Fetches a page without a browser: *)
webFetchImport[ url_, format_ ] :=
    Block[ { Wolfram`Chatbook`Tools`Private`$webSession = Missing[ "NotAvailable" ] },
        Wolfram`Chatbook`Tools`Private`webFetch @ <| "url" -> url, "format" -> format |>
    ];

(* Fetches the text of a page with a mock browser session, which uses the given function for WebExecute: *)
webFetchSession[ url_, webExecute_ ] :=
    Block[ { Wolfram`Chatbook`Tools`Private`$webSession = WebSessionObject[ "Test" ], WebExecute = webExecute, Pause },
        Wolfram`Chatbook`Tools`Private`webFetch @ <| "url" -> url, "format" -> "Plaintext" |>
    ];

withHTMLFile[ html_, function_ ] :=
    With[ { file = FileNameJoin @ { $TemporaryDirectory, CreateUUID[ "WebFetcher-" ] <> ".html" } },
        WithCleanup[
            Export[ file, html, "Text" ],
            function @ file,
            DeleteFile @ file
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Pages That Can't Be Retrieved*)
VerificationTest[
    webFetchImport[ $unreachableURL, "Plaintext" ],
    $$unreachableResult,
    SameTest -> MatchQ,
    TestID   -> "WebFetch-Unreachable-Plaintext-GH#2180"
]

VerificationTest[
    webFetchImport[ URL[ $unreachableURL ], "ImageLinks" ],
    $$unreachableResult,
    SameTest -> MatchQ,
    TestID   -> "WebFetch-Unreachable-ImageLinks-GH#2180"
]

(* The page is imported when the browser can't open it: *)
VerificationTest[
    webFetchSession[ $unreachableURL, Failure[ "WebExecute", <| |> ] & ],
    $$unreachableResult,
    SameTest -> MatchQ,
    TestID   -> "WebFetch-Unreachable-Session-GH#2180"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Retrieved Pages*)
VerificationTest[
    withHTMLFile[ "<html><body><p>Hello</p><p>World</p></body></html>", webFetchImport[ #, "Plaintext" ] & ],
    _String? (StringMatchQ[ "Hello" ~~ WhitespaceCharacter.. ~~ "World" ]),
    SameTest -> MatchQ,
    TestID   -> "WebFetch-Plaintext"
]

VerificationTest[
    withHTMLFile[
        "<html><body><img src=\"https://example.com/image.png\"></body></html>",
        webFetchImport[ #, "ImageLinks" ] &
    ],
    <| "Result" -> { "https://example.com/image.png" }, "String" -> "https://example.com/image.png" |>,
    SameTest -> MatchQ,
    TestID   -> "WebFetch-ImageLinks"
]

VerificationTest[
    webFetchSession[
        $unreachableURL,
        Replace[
            Last @ { ## },
            {
                { "OpenPage" -> _ }      -> Success[ "OpenPage", <| |> ],
                ("LocateElements" -> _)  -> { WebElementObject[ "Test" ] },
                ("ElementText" -> { _ }) -> { "Hello\r\n\n\n\nWorld" }
            }
        ] &
    ],
    "Hello\n\nWorld",
    SameTest -> MatchQ,
    TestID   -> "WebFetch-Session-Plaintext"
]

(* :!CodeAnalysis::EndBlock:: *)
