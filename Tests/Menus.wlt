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
VerificationTest[
    (* Evaluates the check mark Dynamic of a menu item in the Notebook Properties sidebar (AI Settings), with the
       notebook's own "Model" value (raw) and the resolved CurrentChatSettings value (resolved) in place of the two
       settings reads. Gives "Shown" or "Hidden": *)
    sidebarMenuCheckmark[ category_String, value_, raw_, resolved_ ] :=
        sidebarMenuCheckmark[ <| "Category" -> category, "Value" -> value, "Icon" -> None |>, raw, resolved ];

    sidebarMenuCheckmark[ spec_Association, raw_, resolved_ ] := Replace[
        ReleaseHold[
            FirstCase[
                Wolfram`Chatbook`Menus`Private`sidebarMenuItemIcon[
                    spec,
                    NotebookObject[ "sidebar-test-notebook", "sidebar-test-notebook" ]
                ],
                Dynamic[ e_, ___ ] :> HoldComplete @ e,
                HoldComplete @ Missing[ "NoDynamic" ],
                { 0, Infinity }
            ] /. {
                HoldPattern @ CurrentValue[ _, { TaggingRules, "ChatNotebookSettings", "Model" } ] :> raw,
                HoldPattern @ Wolfram`Chatbook`CurrentChatSettings[ _, "Model" ] :> resolved
            }
        ],
        {
            Style[ "\[Checkmark]", FontColor -> _ ] -> "Shown",
            Style[ "\[Checkmark]", ShowContents -> False ] -> "Hidden"
        }
    ];

    (* The single "Automatic" item of the model list of a service that has no model list (Ollama with no server
       running): *)
    noModelListItem[ service_String ] := Last @ Wolfram`Chatbook`UI`Private`makeServiceModelMenu[
        NotebookObject[ "sidebar-test-notebook", "sidebar-test-notebook" ],
        None,
        service,
        Missing[ "NoModelList" ]
    ];

    (* The "Model" value that clicking a menu item writes: *)
    menuItemModel[ item_Association ] :=
        FirstCase[ Normal @ item, HoldPattern[ "Action" :> _[ _, model_ ] ] :> model ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Sidebar Model Check Marks*)
VerificationTest[
    {
        sidebarMenuCheckmark[ "Service", "OpenAI"   , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "LLMKit"   , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "OpenAI"   , Inherited            , "gpt-4"               ],
        sidebarMenuCheckmark[ "Service", "OpenAI"   , { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ],
        sidebarMenuCheckmark[ "Service", "Anthropic", { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ]
    },
    { "Shown", "Hidden", "Shown", "Shown", "Hidden" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-Service-StringModel-GH#1840"
]

VerificationTest[
    {
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4o", "gpt-4"              , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , Inherited            , "gpt-4"               ],
        sidebarMenuCheckmark[ "ModelName", "gpt-4" , { "OpenAI", "gpt-4" }, { "OpenAI", "gpt-4" } ]
    },
    { "Shown", "Hidden", "Shown", "Shown" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-ModelName-StringModel-GH#1840"
]

(* These forms already worked. The "Automatic" item of a service with no model list is checked for a model with that
   "Service" but no "Name": *)
VerificationTest[
    With[
        {
            llmKit = <| "Service" -> "LLMKit", "Name" -> Automatic |>,
            openAI = <| "Service" -> "OpenAI", "Name" -> "gpt-4" |>,
            ollama = <| "Service" -> "Ollama" |>,
            rules  = { "Service" -> "OpenAI", "Name" -> "gpt-4" }
        },
        {
            sidebarMenuCheckmark[ "Service"  , "LLMKit", llmKit   , llmKit ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", llmKit   , llmKit ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", Inherited, openAI ],
            sidebarMenuCheckmark[ "ModelName", "gpt-4" , Inherited, openAI ],
            sidebarMenuCheckmark[ noModelListItem[ "Ollama" ], ollama, ollama ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI", rules    , rules  ],
            sidebarMenuCheckmark[ "ModelName", "gpt-4" , rules    , rules  ]
        }
    ],
    { "Shown", "Hidden", "Shown", "Shown", "Shown", "Shown", "Shown" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-AssociationModel"
]

(* An explicit "Model" -> Automatic means $DefaultModel (GH#1838). An item with "Value" -> None must not be checked for
   this, or for a value that isn't a model: *)
VerificationTest[
    Block[ { $DefaultModel = <| "Service" -> "Anthropic", "Name" -> "claude-test" |> },
        {
            sidebarMenuCheckmark[ "Service"  , "Anthropic"  , Automatic, Automatic ],
            sidebarMenuCheckmark[ "Service"  , "LLMKit"     , Automatic, Automatic ],
            sidebarMenuCheckmark[ "ModelName", "claude-test", Automatic, Automatic ],
            sidebarMenuCheckmark[ "ModelName", None         , Automatic, Automatic ],
            sidebarMenuCheckmark[ "Service"  , "OpenAI"     , 123      , 123       ],
            sidebarMenuCheckmark[ "ModelName", None         , 123      , 123       ]
        }
    ],
    { "Shown", "Hidden", "Shown", "Hidden", "Hidden", "Hidden" },
    SameTest -> MatchQ,
    TestID   -> "SidebarCheckmark-OtherModelValues-GH#1840"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Service Without a Model List*)

(* The "Automatic" item had no "Icon", so it got the red placeholder square in the sidebar and in the chat cell menu: *)
VerificationTest[
    With[ { item = noModelListItem[ "Ollama" ] },
        {
            FreeQ[
                Wolfram`Chatbook`Menus`Private`sidebarMenuItemIcon[
                    item,
                    NotebookObject[ "sidebar-test-notebook", "sidebar-test-notebook" ]
                ],
                _Graphics
            ],
            FreeQ[ Wolfram`Chatbook`Menus`Private`menuItemIcon @ item, _Graphics ]
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "NoModelList-Icon-GH#1935"
]

(* The item is checked for the value that clicking it writes, and only for its own service: *)
VerificationTest[
    With[ { item = noModelListItem[ "Ollama" ], model = menuItemModel @ noModelListItem[ "Ollama" ] },
        {
            model,
            sidebarMenuCheckmark[ item, model, model ],
            sidebarMenuCheckmark[ item, Inherited, model ],
            sidebarMenuCheckmark[ item, { "Ollama", Automatic }, { "Ollama", Automatic } ],
            sidebarMenuCheckmark[ item, <| "Service" -> "Ollama", "Name" -> "llama3" |>, <| "Service" -> "Ollama", "Name" -> "llama3" |> ],
            sidebarMenuCheckmark[ item, <| "Service" -> "OpenAI", "Name" -> Automatic |>, <| "Service" -> "OpenAI", "Name" -> Automatic |> ],
            sidebarMenuCheckmark[ item, <| "Service" -> "LLMKit", "Name" -> Automatic |>, <| "Service" -> "LLMKit", "Name" -> Automatic |> ]
        }
    ],
    { <| "Service" -> "Ollama", "Name" -> Automatic |>, "Shown", "Shown", "Shown", "Hidden", "Hidden", "Hidden" },
    SameTest -> MatchQ,
    TestID   -> "NoModelList-Checkmark-GH#1935"
]

(* An explicit or unset "Model" means $DefaultModel, so the item is checked only when that is the service's Automatic: *)
VerificationTest[
    With[ { item = noModelListItem[ "Ollama" ] },
        {
            Block[ { $DefaultModel = <| "Service" -> "LLMKit", "Name" -> Automatic |> },
                {
                    sidebarMenuCheckmark[ item, Automatic, Automatic ],
                    sidebarMenuCheckmark[ item, Inherited, Automatic ]
                }
            ],
            Block[ { $DefaultModel = <| "Service" -> "Ollama", "Name" -> Automatic |> },
                sidebarMenuCheckmark[ item, Automatic, Automatic ]
            ]
        }
    ],
    { { "Hidden", "Hidden" }, "Shown" },
    SameTest -> MatchQ,
    TestID   -> "NoModelList-Checkmark-DefaultModel-GH#1935"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Advanced Settings*)

(* The advanced settings of a notebook (its Notebook Properties in the sidebar) have a checkbox for its own
   "AutoApplyNotebookEdits". Not for a cell, nor in the cloud, which has no notebook tools. *)
VerificationTest[
    UsingFrontEnd @ Module[ { nb, headers },
        WithCleanup[
            nb = NotebookPut[ Notebook @ { Cell[ "x", "Text" ] }, Visible -> False ];
            headers = Function[ { target, cloud },
                Block[ { Wolfram`Chatbook`Common`$cloudNotebooks = cloud },
                    Cases[
                        Wolfram`Chatbook`Common`createMenuAdvancedSettings[ target, None ],
                        KeyValuePattern @ { "Type" -> "Header", "Label" -> Dynamic[ FEPrivate`FrontEndResource[ "ChatbookStrings", name_ ] ] } :> name
                    ]
                ]
            ];
            { headers[ nb, False ], headers[ First @ Cells @ nb, False ], headers[ nb, True ] },
            NotebookClose @ nb
        ]
    ],
    {
        { "UIAdvancedTemperature", "UIAdvancedToolCallFrequency", "UIAdvancedRoles", "UIAdvancedNotebookEdits" },
        { "UIAdvancedTemperature", "UIAdvancedToolCallFrequency", "UIAdvancedRoles" },
        { "UIAdvancedTemperature", "UIAdvancedToolCallFrequency", "UIAdvancedRoles" }
    },
    SameTest -> MatchQ,
    TestID   -> "AdvancedSettings-NotebookEdits"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Label Wrapping*)

(* A button's label must wrap before it reaches the edge of the menu, which also has to fit the icon. These labels (the
   French and Spanish "UIAddAndManagePersonas") were clipped at the default width instead of using a second line: *)
VerificationTest[
    UsingFrontEnd @ Module[ { height, short },
        height[ label_ ] := Module[ { nb },
            WithCleanup[
                nb = NotebookPut[
                    Notebook[
                        {
                            Cell[
                                BoxData @ ToBoxes @ Wolfram`Chatbook`Menus`MakeMenu[
                                    { <| "Type" -> "Button", "Label" -> label, "Icon" -> Graphics @ { }, "Action" :> Null |> },
                                    TaggingRules -> <| "IsRoot" -> True |>
                                ],
                                "AttachedChatMenu"
                            ]
                        },
                        StyleDefinitions -> "Chatbook.nb"
                    ],
                    Visible -> False
                ];
                Last @ ImageDimensions @ Rasterize @ nb,
                NotebookClose @ nb
            ]
        ];
        short = height[ "Personas" ];
        {
            height[ "Ajouter et g\[EAcute]rer des personnages\[Ellipsis]" ] > short,
            height[ "Agregar y administrar personas\[Ellipsis]" ] > short
        }
    ],
    { True, True },
    SameTest -> MatchQ,
    TestID   -> "ButtonLabel-Wraps-Bug#447860"
]

(* :!CodeAnalysis::EndBlock:: *)
