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
(* :!CodeAnalysis::Disable::VariableError::Block:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)

(* Caches that live for the whole session are bounded (see addToCache in Common.wl). cacheBehavior gives a cache room
   for 4 entries, calls f on each input and gives the number of entries after each call. When a cache is full, its
   oldest half is discarded, so 10 new keys give the lengths in $cacheBehavior. It then replaces the stored values with
   "Cached" and calls f on the last input again, which must give "Cached", so that f looks up the key that it stores: *)
VerificationTest[
    cacheBehavior // Attributes = { HoldFirst };
    cacheBehavior[ { cache_Symbol, size_Symbol }, f_, inputs_List ] :=
        Block[ { cache = <| |>, size = 4 },
            {
                Table[ f @ input; Length @ cache, { input, inputs } ],
                cache = "Cached" & /@ cache; f @ Last @ inputs
            }
        ];
    $cacheBehavior = { { 1, 2, 3, 4, 3, 4, 3, 4, 3, 4 }, "Cached" },
    { { 1, 2, 3, 4, 3, 4, 3, 4, 3, 4 }, "Cached" },
    SameTest -> MatchQ,
    TestID   -> "Caches-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*addToCache*)

(* A full cache keeps its newest half before the new entry is added: *)
VerificationTest[
    Module[ { cache = <| |>, values },
        values = Table[
            Wolfram`Chatbook`Common`addToCache[ cache, 4, key, ToUpperCase @ key ],
            { key, { "a", "b", "c", "d", "e" } }
        ];
        { values, cache }
    ],
    { { "A", "B", "C", "D", "E" }, <| "c" -> "C", "d" -> "D", "e" -> "E" |> },
    SameTest -> MatchQ,
    TestID   -> "Caches-AddToCache"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Bounded Caches*)
VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Formatting`Private`$correctedCodeCache,
            Wolfram`Chatbook`Formatting`Private`$maxCorrectedCodeCacheSize
        },
        Wolfram`Chatbook`Formatting`Private`autoCorrectWLCodeBlock,
        Table[ "x + " <> ToString @ i, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-CorrectedCode"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Formatting`Private`$externalLanguageCache,
            Wolfram`Chatbook`Formatting`Private`$maxExternalLanguageCacheSize
        },
        Wolfram`Chatbook`Formatting`Private`externalLanguageQ,
        Table[ "lang" <> ToString @ i, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-ExternalLanguage"
]

(* A failed import is checked for a cloud URL, which needs a $CloudBase: *)
VerificationTest[
    Block[ { $CloudBase = "https://www.wolframcloud.com/" },
        cacheBehavior[
            {
                Wolfram`Chatbook`Formatting`Private`$importedImageCache,
                Wolfram`Chatbook`Formatting`Private`$maxImportedImageCacheSize
            },
            Wolfram`Chatbook`Formatting`Private`importImage,
            Table[ FileNameJoin @ { $TemporaryDirectory, "missing-image-" <> ToString @ i <> ".png" }, { i, 10 } ]
        ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-ImportedImage"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Formatting`Private`$resizedImageCache,
            Wolfram`Chatbook`Formatting`Private`$maxResizedImageCacheSize
        },
        Wolfram`Chatbook`Formatting`Private`resizeImage,
        Table[ Image @ { { i / 10 } }, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-ResizedImage"
]

VerificationTest[
    cacheBehavior[
        { Wolfram`Chatbook`Formatting`Private`$boxCache, Wolfram`Chatbook`Formatting`Private`$maxBoxCacheSize },
        CachedBoxes,
        Table[ { i }, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-BoxCache"
]

VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Formatting`Private`$boxQueueCache =
                AssociationMap[ RowBox @ { ToString @ # } &, Range[ 10 ] ]
        },
        cacheBehavior[
            {
                Wolfram`Chatbook`Formatting`Private`$base64Cache,
                Wolfram`Chatbook`Formatting`Private`$maxBase64CacheSize
            },
            Wolfram`Chatbook`Formatting`Private`getBase64,
            Range[ 10 ]
        ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-Base64"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Formatting`Private`$decodedBase64Cache,
            Wolfram`Chatbook`Formatting`Private`$maxDecodedBase64CacheSize
        },
        DisplayBase64Boxes,
        Table[ BaseEncode @ BinarySerialize @ RawBoxes @ RowBox @ { ToString @ i }, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-DecodedBase64"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Formatting`Private`$entityBoxesCache,
            Wolfram`Chatbook`Formatting`Private`$maxEntityBoxesCacheSize
        },
        Wolfram`Chatbook`Formatting`Private`formatEntityBoxes,
        Table[ RowBox @ { "List", "[", ToString @ i, "]" }, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-EntityBoxes"
]

(* WolframAlpha is replaced here, so that the test doesn't need the internet: *)
VerificationTest[
    Block[ { WolframAlpha = RowBox @ { ## } & },
        cacheBehavior[
            {
                Wolfram`Chatbook`Formatting`Private`$freeformBoxesCache,
                Wolfram`Chatbook`Formatting`Private`$maxFreeformBoxesCacheSize
            },
            Wolfram`Chatbook`Formatting`Private`formatNLInputSlow,
            Table[ "\"query " <> ToString @ i <> "\"", { i, 10 } ]
        ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-FreeformBoxes"
]

VerificationTest[
    cacheBehavior[
        { Wolfram`Chatbook`TeXBoxes`Private`$texBoxesCache, Wolfram`Chatbook`TeXBoxes`Private`$maxTeXBoxesCacheSize },
        Wolfram`Chatbook`Common`makeTeXBoxes,
        Table[ "x^{" <> ToString @ i <> "}", { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-TeXBoxes-GH#1928"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`Sandbox`Private`$simpleFormattingCache,
            Wolfram`Chatbook`Sandbox`Private`$maxSimpleFormattingCacheSize
        },
        Function[ expr, Wolfram`Chatbook`Sandbox`Private`simpleFormattingQ @ expr ],
        Table[ { i }, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-SimpleFormatting-GH#1928"
]

VerificationTest[
    cacheBehavior[
        {
            Wolfram`Chatbook`FrontEnd`Private`$openerViewCache,
            Wolfram`Chatbook`FrontEnd`Private`$maxOpenerViewCacheSize
        },
        Function[ content, Wolfram`Chatbook`Common`openerView[ { "label", content, "Tool" }, False ] ],
        Table[ "content " <> ToString @ i, { i, 10 } ]
    ],
    $cacheBehavior,
    SameTest -> MatchQ,
    TestID   -> "Caches-OpenerView-GH#1928"
]

(* The caches of tool call views and evaluator results don't keep the expressions they were given (a tool call's
   content over 50,000 bytes is only kept compressed): *)
VerificationTest[
    Module[ { content = StringRepeat[ "x", 60000 ] },
        Block[
            {
                Wolfram`Chatbook`FrontEnd`Private`$openerViewCache       = <| |>,
                Wolfram`Chatbook`Sandbox`Private`$simpleFormattingCache = <| |>
            },
            Wolfram`Chatbook`Common`openerView[ { "label", content, "Tool" }, False ];
            With[ { result = { content } }, Wolfram`Chatbook`Sandbox`Private`simpleFormattingQ @ result ];
            {
                Length /@ {
                    Wolfram`Chatbook`FrontEnd`Private`$openerViewCache,
                    Wolfram`Chatbook`Sandbox`Private`$simpleFormattingCache
                },
                (* Normal, since FreeQ doesn't look at the keys of an association: *)
                FreeQ[
                    Normal @ {
                        Wolfram`Chatbook`FrontEnd`Private`$openerViewCache,
                        Wolfram`Chatbook`Sandbox`Private`$simpleFormattingCache
                    },
                    content
                ]
            }
        ]
    ],
    { { 1, 1 }, True },
    SameTest -> MatchQ,
    TestID   -> "Caches-Keys-Hashed-GH#1928"
]

(* The tool call shows the code that was evaluated, which toSandboxSegments stores. Code that isn't stored (here, the
   oldest code, which was discarded) is shown as it is: *)
VerificationTest[
    Block[
        {
            Wolfram`Chatbook`Sandbox`Private`$normalizedSandboxStringCache        = <| |>,
            Wolfram`Chatbook`Sandbox`Private`$maxNormalizedSandboxStringCacheSize = 4
        },
        {
            Table[
                Wolfram`Chatbook`Sandbox`Private`toSandboxSegments[ "f[" <> ToString @ i ];
                Length @ Wolfram`Chatbook`Sandbox`Private`$normalizedSandboxStringCache,
                { i, 10 }
            ],
            Wolfram`Chatbook`Sandbox`Private`sandboxStringNormalize /@ { "f[10", "f[1" }
        }
    ],
    { First @ $cacheBehavior, { "f[10]", "f[1" } },
    SameTest -> MatchQ,
    TestID   -> "Caches-NormalizedSandboxString-GH#1928"
]

(* The opener row of a streaming tool call toggles its display's open variable, so the open and closed rows are
   different entries, and displays don't share rows: *)
VerificationTest[
    Module[ { open1 = False, open2 = False, right, down, row2 },
        {
            cacheBehavior[
                {
                    Wolfram`Chatbook`Formatting`Private`$streamingOpenerRowCache,
                    Wolfram`Chatbook`Formatting`Private`$maxStreamingOpenerRowCacheSize
                },
                Function[ label, Wolfram`Chatbook`Formatting`Private`streamingOpenerRow[ label, Right, Hold @ open1 ] ],
                Table[ "label " <> ToString @ i, { i, 10 } ]
            ],
            Block[ { Wolfram`Chatbook`Formatting`Private`$streamingOpenerRowCache = <| |> },
                right = Wolfram`Chatbook`Formatting`Private`streamingOpenerRow[ "label", Right, Hold @ open1 ];
                down  = Wolfram`Chatbook`Formatting`Private`streamingOpenerRow[ "label", Down, Hold @ open1 ];
                row2  = Wolfram`Chatbook`Formatting`Private`streamingOpenerRow[ "label", Right, Hold @ open2 ];
                { right =!= down, FreeQ[ row2, HoldPattern @ open1 ], ! FreeQ[ row2, HoldPattern @ open2 ] }
            ]
        }
    ],
    { $cacheBehavior, { True, True, True } },
    SameTest -> MatchQ,
    TestID   -> "Caches-StreamingOpenerRow"
]

(* :!CodeAnalysis::EndBlock:: *)
