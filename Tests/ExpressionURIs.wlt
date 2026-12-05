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

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*GetExpressionURIs*)

(* A stray "![", here a link to a web address, stays text with the text after it. Only the link to an attachment
   becomes its expression: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$attachments = <| |> },
        GetExpressionURIs @ StringJoin[
            "See ![build](https://img.shields.io/x.svg) and more text ",
            MakeExpressionURI @ Graphics @ Disk[ ],
            " after"
        ]
    ],
    { "See ![build](https://img.shields.io/x.svg) and more text ", _Graphics, " after" },
    SameTest -> MatchQ,
    TestID   -> "GetExpressionURIs-StrayLink-GH#2053"
]

(* Links to attachments still become their expressions: two in a row, one with brackets and quotes in its label, and
   one whose address is the key alone *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$attachments = <| |> },
        Module[ { link, key },
            link = MakeExpressionURI @ Graphics @ Disk[ ];
            key  = First @ StringCases[ link, "content-" ~~ WordCharacter.. ];
            {
                GetExpressionURIs @ StringJoin[ "a ", link, " b ", MakeExpressionURI @ Graphics @ Circle[ ], " c" ],
                GetExpressionURIs @ StringJoin[ "a ![Plot[Sin[x], \"a\"]](attachment://", key, ") b" ],
                GetExpressionURIs @ StringJoin[ "a ![Image](", key, ") b" ]
            }
        ]
    ],
    {
        { "a ", _Graphics, " b ", _Graphics, " c" },
        { "a ", _Graphics, " b" },
        { "a ", _Graphics, " b" }
    },
    SameTest -> MatchQ,
    TestID   -> "GetExpressionURIs-Links"
]

(* Without a link to an attachment, a string of many stray links comes back unchanged, and fast. Each "![" was tried
   against every later "](...)", which took several seconds for 200 links: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$attachments = <| |> },
        Module[ { str },
            str = StringRiffle[ ConstantArray[ "![b](https://x/y.svg)", 300 ], " t " ];
            TimeConstrained[ GetExpressionURIs[ str ] === { str }, 2, $TimedOut ]
        ]
    ],
    True,
    SameTest -> MatchQ,
    TestID   -> "GetExpressionURIs-ManyStrayLinks-GH#2053"
]

(* Tooltip -> True gives each expression its link's label as a tooltip, as GetExpressionURI does, also when a wrapper
   is given. The option had no effect: *)
VerificationTest[
    Block[ { Wolfram`Chatbook`Common`$attachments = <| |> },
        Module[ { link },
            link = MakeExpressionURI @ Graphics @ Disk[ ];
            {
                GetExpressionURIs[ "a " <> link, Tooltip -> True ],
                GetExpressionURIs[ "a " <> link, HoldForm, Tooltip -> True ]
            }
        ]
    ],
    {
        { "a ", Tooltip[ _Graphics, "Image" ] },
        { "a ", HoldForm @ Tooltip[ _Graphics, "Image" ] }
    },
    SameTest -> MatchQ,
    TestID   -> "GetExpressionURIs-Tooltip-GH#2057"
]
