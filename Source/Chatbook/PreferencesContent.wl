(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`PreferencesContent`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                  ];
Needs[ "Wolfram`Chatbook`Common`"           ];
Needs[ "Wolfram`Chatbook`Errors`"           ];
Needs[ "Wolfram`Chatbook`PersonaManager`"   ];
Needs[ "Wolfram`Chatbook`Personas`"         ];
Needs[ "Wolfram`Chatbook`PreferencesUtils`" ];
Needs[ "Wolfram`Chatbook`ToolManager`"      ];
Needs[ "Wolfram`Chatbook`UI`"               ];

(* NOTE: the "controlText", "leadinText", "checkboxText", "subsectionText", styles are defined in the Preferences dialog's stylesheet *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$preferencesWidth        = 640;
$cloudPreferencesHeight  = 415;

$preferencesPages = { "Services", "Notebooks", "Personas", "Tools" };
$$preferencesPage = Alternatives @@ $preferencesPages;

$preferencesScope := $FrontEnd;
$inFrontEndScope  := MatchQ[ OwnValues @ $preferencesScope, { _ :> $FrontEnd|_FrontEndObject } ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Cloud Overrides*)
$displayedPreferencesPages := $preferencesPages;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Main*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*createPreferencesContent*)
(* Displays all the content found in the "AI Settings" tab in the preferences dialog. *)
createPreferencesContent // beginDefinition;

createPreferencesContent[ ] := Enclose[
    Module[ { tabs, tabView, reset, allowAICheckbox },
        (* Retrieve the dynamic content for each preferences tab, confirming that it matches the expected types: *)
        allowAICheckbox = If[ sufficientVersionQ[ 16.0 ], Pane[ allowAISettings[ ], FrameMargins -> { { 10, 10 }, { 0, 0 } } ], Nothing ];

        (* buildID makes each rebuild's boxes unique, so the front end replaces the DynamicModule and runs its
           Initialization again instead of keeping the old instance with stale service and model values: *)
        DynamicModule[ { buildID = CreateUUID[ ], tab, dmPrefCache, default, service, model, state, serviceSelector = $loadingPopupMenu, modelNameSelector = $loadingPopupMenu },

            tabs = createTabViewTabs[ $displayedPreferencesPages, dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ];

            (* Create a TabView for the preferences content, with the tab state stored in the FE's private options: *)
            tabView = TabView[
                tabs,
                Dynamic @ tab,
                Background   -> None,
                FrameMargins -> { { 2, 2 }, { 2, 3 } },
                ImageMargins -> { { 10, 10 }, { 2, 2 } },
                ImageSize    -> { Scaled[ 1 ], Automatic },
                LabelStyle   -> "feTabView" (* Defined in the SystemDialog stylesheet: *)
            ];

            (* Create a reset button that will reset preferences to default settings: *)
            reset = Pane[ resetButton[ Dynamic @ tab, Dynamic @ dmPrefCache ], ImageMargins -> { { 20, 0 }, { 0, 10 } }, ImageSize -> Scaled[ 1 ] ];

            (* Arrange the TabView and reset button in a Grid layout with vertical spacers: *)
            makeScrollableInCloud @ Grid[
                {
                    $verticalSpacer,
                    If[ allowAICheckbox === Nothing, Nothing, { allowAICheckbox, SpanFromLeft } ],
                    { tabView, "" },
                    $verticalSpacer,
                    { reset, SpanFromLeft },
                    $verticalSpacer
                },
                Alignment  -> Left,
                BaseStyle  -> "defaultGrid",  (* Defined in the SystemDialog stylesheet *)
                AutoDelete -> False,
                FrameStyle -> { AbsoluteThickness[ 1 ], color @ "Gray90_33" },
                Dividers   -> { False, { If[ allowAICheckbox === Nothing, 4, 5 ] -> True } },
                Spacings   -> { 0, 0.7 }
            ],

            Initialization   :> (
                dmPrefCache = CurrentChatSettings[ $FrontEnd ];
                tab = Lookup[ dmPrefCache, "CurrentPreferencesTab", "Services", Replace[ #, $$unspecified -> "Services" ]& ];

                default = Lookup[ dmPrefCache, "Model" ];
                service = ConfirmBy[ extractServiceName @ default, StringQ, "ServiceName" ];
                model   = ConfirmMatch[ extractModelName @ default, _String | Automatic, "ModelName" ];
                state   = If[ modelListCachedQ @ service, "Loaded", "Loading" ];

                serviceSelector = makeServiceSelector[
                    <|
                        $availableServices,
                        "LLMKit" -> <|
                            "Service" -> "Wolfram AI Access",
                            (* CLOUD-27832: ImageSizeAction doesn't work, so resize Graphics before displaying it. This change does not affect Desktop. *)
                            "Icon" -> Replace[ chatbookExpression[ "llmkit-dialog-sm" ], RawBoxes[ a_[ b___, ImageSize -> _, c___ ] ] :> RawBoxes[ a[ b, ImageSize -> { 21, 21 }, c ] ] ]
                        |>
                    |>,
                    dmPrefCache, service, model, modelNameSelector, state ];

                modelNameSelector = catchAlways @ makeModelNameSelector[ dmPrefCache, service, model, modelNameSelector, state ];

                state = "Loaded";
            ),
            SynchronousInitialization -> False,
            UnsavedVariables          :> { buildID, state },
            (* tab is unset if the content is replaced before its asynchronous Initialization has run: *)
            Deinitialization          :> If[
                MatchQ[ tab, $$preferencesPage ] &&
                    tab =!= Replace[ CurrentChatSettings[ $FrontEnd, "CurrentPreferencesTab" ], $$unspecified -> "Services" ],
                CurrentChatSettings[ $FrontEnd, "CurrentPreferencesTab" ] = tab
            ]

        ]
    ],
    throwInternalFailure
];

createPreferencesContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeScrollableInCloud*)
makeScrollableInCloud // beginDefinition;

makeScrollableInCloud[ expr_ ] /; $CloudEvaluation :=
    Pane[ Pane[ expr, ImageMargins -> { { 0, 10 }, { 0, 0 } } ],
          ImageSize  -> { $preferencesWidth, $cloudPreferencesHeight },
          Scrollbars -> { None, True }
    ];

makeScrollableInCloud[ expr_ ] :=
    Pane @ expr;

makeScrollableInCloud // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*allowAISettings*)

allowAISettings // beginDefinition;

allowAISettings[ ] :=
    highlightControl[
        prefsCheckbox[
            Function[ setAllowExternalLLMConnectivity @ TrueQ @ # ],
            tr[ "PreferencesContentAllowAILabel" ],
            Hold @ allowExternalLLMConnectivityQ[ ]
        ],
        "Services",
        "AllowAI"
    ];

allowAISettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*AllowExternalLLMConnectivity*)
(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setAllowExternalLLMConnectivity*)
setAllowExternalLLMConnectivity // beginDefinition;

setAllowExternalLLMConnectivity[ value: True|False ] := (
    CurrentValue[ $FrontEnd, "AllowExternalLLMConnectivity" ] = value;
    (* The front end would also update the kernel, but only after this evaluation finishes: *)
    setKernelAllowExternalLLMConnectivity @ value;
    updateDynamics[ "Preferences" ];
    value
);

setAllowExternalLLMConnectivity // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*setKernelAllowExternalLLMConnectivity*)
setKernelAllowExternalLLMConnectivity // beginDefinition;

setKernelAllowExternalLLMConnectivity[ value: True|False ] :=
    With[ { protected = MemberQ[ Attributes @ System`$AllowExternalLLMConnectivity, Protected ] },
        Unprotect @ System`$AllowExternalLLMConnectivity;
        System`$AllowExternalLLMConnectivity = value;
        If[ protected, Protect @ System`$AllowExternalLLMConnectivity ];
        value
    ];

setKernelAllowExternalLLMConnectivity // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createTabViewTabs*)
createTabViewTabs // beginDefinition;

Attributes[ createTabViewTabs ] = { HoldRest };

createTabViewTabs[ pages: { __String }, dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] :=
    createTabViewTab[ #, dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ]& /@ pages;

createTabViewTabs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*createTabViewTab*)
createTabViewTab // beginDefinition;

Attributes[ createTabViewTab ] = { HoldRest };

createTabViewTab[ name_String, dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := {
    name,
    tr[ "PreferencesContent" <> name <> "Tab" ] -> preferencesContent[ name, dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ]
};

createTabViewTab // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*preferencesContent*)
(* Define dynamic content for each of the preferences tabs. *)
preferencesContent // beginDefinition;

Attributes[ preferencesContent ] = { HoldRest };

(* Content for the "Notebooks" tab: *)
preferencesContent[ "Notebooks", dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] :=
    notebookSettingsPanel[ dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ];

(* Content for the "Personas" tab: *)
preferencesContent[ "Personas", dmPrefCache_, ___ ] := personaSettingsPanel[ Dynamic @ dmPrefCache ];

(* Content for the "Services" tab: *)
preferencesContent[ "Services", dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] :=
    servicesSettingsPanel[ dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ];

(* Content for the "Tools" tab: *)
preferencesContent[ "Tools", dmPrefCache_, ___ ] := toolSettingsPanel[ Dynamic @ dmPrefCache ];

preferencesContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*disabledAIOverlayBanner*)

disabledAIOverlayBanner // beginDefinition;

disabledAIOverlayBanner[ "Admin" ] :=
Framed[
    Grid[
        { {
            chatbookExpression[ "DisabledByAdmin" ],
            Grid[
                {
                    { tr @ "PreferencesContentAIDisabledByAdmin" },
                    {
                        Button[
                            Style[
                                tr @ "PreferencesContentAIDisabledLearnMore",
                                FontColor ->
                                    Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                                        color @ "Blue_55B1D8_5BA6C8",
                                        color @ "Blue_008AC5_3FB9F9"
                                    ],
                                FontSize  -> 13,
                                FontSlant -> Italic
                            ],
                            SystemOpen @ "https://wolfr.am/AIAccessDisabled",
                            Appearance -> "Suppressed",
                            ImageSize  -> Automatic
                        ]
                    }
                },
                Alignment -> { Left, Center },
                BaseStyle -> { FontSize -> 14 },
                Spacings  -> { 0, 0.1 }
            ]
        } },
        Alignment -> { Left, Center },
        Spacings  -> { 1.0, 0 }
    ],
    Alignment      -> { Left, Top },
    Background     -> color @ "Gray100_10",
    FrameMargins   -> 14,
    FrameStyle     -> LightDarkSwitched @ RGBColor["#EBEBEB"],
    ImageMargins   -> { { 0, 0 }, { 10, 0 } },
    ImageSize      -> Scaled[ 1 ],
    RoundingRadius -> 8
];

disabledAIOverlayBanner[ "User" ] :=
Framed[
    Grid[
        { {
            chatbookExpression[ "DisabledByAdmin" ], (* same icon as admin *)
            Style[ tr @ "PreferencesContentAIDisabledByUser", FontSize -> 14 ]
        } },
        Alignment -> { Left, Center },
        Spacings  -> { 1.0, 0 }
    ],
    Alignment      -> { Left, Top },
    Background     -> LightDarkSwitched @ GrayLevel[ 1 ],
    FrameMargins   -> 14,
    FrameStyle     -> LightDarkSwitched @ RGBColor["#EBEBEB"],
    ImageMargins   -> { { 0, 0 }, { 10, 0 } },
    ImageSize      -> Scaled[ 1 ],
    RoundingRadius -> 8
];

disabledAIOverlayBanner // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*localAIOnly*)

localAIOnly // beginDefinition;

localAIOnly[ ] := Which[
    (* if disabled via license *)
    Lookup[
        First[ Select[ CurrentValue[ "ActivationInformation" ], #Status === "Active"& ], <| |> ],
        "Features",
        True, (* i.e. there's no active license, in which case I don't know how you got here *)
        !MemberQ[ #, "LLMSupport" ]&
    ],
        { True, "Admin" },

    (* if disabled via ERP *)
    Lookup[
        Lookup[ CurrentValue[ "WolframAccountInformation" ], "ServerMetadata", <| |>, Replace[ #, Except[ _Association?AssociationQ ] -> <| |> ]& ],
        "LLMFeaturesPermitted",
        False,
        # === False&
    ],
        { True, "Admin" },

    (* if disabled via Preferences checkbox. Don't read CurrentValue[ $FrontEnd, "AllowExternalLLMConnectivity" ] here:
       this runs while building the preferences content, and that read makes the content rebuild whenever any
       $FrontEnd option changes. *)
    ! allowExternalLLMConnectivityQ[ ],
        { True, "User" },

    True,
        { False, "Unused" }
];

localAIOnly // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*disabledAIOverlay*)

disabledAIOverlay // beginDefinition;

(* Option 1: Overlay
    Pros: can more closely match OS TabView background color
    Cons: ImageSize not well determined and can push Preferences reset button fairly low to the bottom of a pane *)
(* disabledAIOverlay[ content_ ] :=
If[ $preferencesContentEnabledQ,
    content
    ,
    DynamicModule[ { imageSize = { Scaled[ 1 ], Scaled[ 1 ] } },
        Grid[
            {
                { disabledAIOverlayBanner[ ] },
                {
                    Overlay[
                        {
                            Pane[ content, Alignment -> { Left, Top }, AppearanceElements -> None, ImageSize -> Dynamic @ imageSize ],
                            Deploy @ Graphics[
                                Background -> Switch[ $OperatingSystem,
                                    "MacOSX", LightDarkSwitched[ GrayLevel[ 0.9745098039215686, 0.5 ], GrayLevel[ 0.15686274509803920, 0.5 ] ],
                                    _,        LightDarkSwitched[ GrayLevel[ 0.9607843137254901, 0.5 ], GrayLevel[ 0.15294117647058822, 0.5 ] ] ],
                                ImageSize  -> Dynamic @ imageSize ]
                        },
                        { 1, 2 },
                        2
                    ]
                }
            },
            Alignment -> { Left, Top },
            Spacings  -> { 0, 0 }
        ]
    ]
]; *)

(* Option 2: ContentsOpacity
    Pros: easier to implement; does not push down reset button
    Cons: Enabled -> False does not disable all mouse-hover elements (e.g. tooltips, also can delete installed personas) *)

disabledAIOverlay[ content_, { localAIOnlyQ_, type_String } ] :=
If[ TrueQ @ localAIOnlyQ, (* Cloud may not be aware of new licence bit *)
    Grid[
        {
            { disabledAIOverlayBanner @ type },
            {
                 (* "controlText" isn't a 1-to-1 match with the enabled state, but it's close *)
                RawBoxes @ Cell[ BoxData @ ToBoxes @
                    Style[ content, "controlText", Enabled -> False ],
                    Background -> Switch[ $OperatingSystem,
                        "MacOSX", LightDarkSwitched[ GrayLevel[ 0.9745098039215686, 0.5 ], GrayLevel[ 0.15686274509803920, 0.5 ] ],
                        _,        LightDarkSwitched[ GrayLevel[ 0.9607843137254901, 0.5 ], GrayLevel[ 0.15294117647058822, 0.5 ] ]
                    ],
                    Enabled            -> False,
                    PrivateCellOptions -> { "ContentsOpacity" -> 0.25 }
                ]
            }
        },
        Alignment -> { Left, Top },
        Spacings  -> { 0, 0 }
    ]
    ,
    content
];


disabledAIOverlay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebooks*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*notebookSettingsPanel*)
notebookSettingsPanel // beginDefinition;

Attributes[ notebookSettingsPanel ] = { HoldAll };

notebookSettingsPanel[ dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] :=
    DynamicModule[
        (* Display a progress indicator until content is loaded via initialization: *)
        { display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] },
        Dynamic @ display,
        (* createNotebookSettingsPanel is called to initialize the content of the panel: *)
        Initialization :> (display = disabledAIOverlay[
            createNotebookSettingsPanel[ dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ],
            localAIOnly[ ]
        ]),
        SynchronousInitialization -> False
    ];

notebookSettingsPanel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*createNotebookSettingsPanel*)
createNotebookSettingsPanel // beginDefinition;

Attributes[ createNotebookSettingsPanel ] = { HoldAll };

(* Cache the content in case panel is redrawn: *)
createNotebookSettingsPanel[ dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Enclose[
    Module[
        {
            defaultSettingsContent,
            instructionsLabel, instructionsContent,
            interfaceLabel, interfaceContent,
            featuresLabel, featuresContent,
            content
        },

        (* Retrieve and confirm the content for default settings: *)
        defaultSettingsContent = ConfirmMatch[
            makeDefaultSettingsContent[ dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ],
            Except[ _makeDefaultSettingsContent ],
            "DefaultSettings"
        ];

        (* Label for the standing instructions section: *)
        instructionsLabel = subsectionText @ tr[ "PreferencesContentSubsectionInstructions" ];

        (* Retrieve and confirm the content for personalization: *)
        instructionsContent = ConfirmMatch[
            makeInstructionsContent[ Dynamic @ dmPrefCache ],
            Except[ _makeInstructionsContent ],
            "Instructions"
        ];

        (* Label for the interface section using a style from SystemDialog.nb: *)
        interfaceLabel = subsectionText @ tr[ "PreferencesContentSubsectionChat" ];

        (* Retrieve and confirm the content for the chat notebook interface,
           ensuring it is not an error from makeInterfaceContent: *)
        interfaceContent = ConfirmMatch[
            makeInterfaceContent[ Dynamic @ dmPrefCache ],
            Except[ _makeInterfaceContent ],
            "Interface"
        ];

        (* Label for the features section using a style from SystemDialog.nb: *)
        featuresLabel = subsectionText @ tr[ "PreferencesContentSubsectionFeatures" ];

        (* Retrieve and confirm the content for the chat notebook features,
           ensuring it is not an error from makeFeaturesContent: *)
        featuresContent = ConfirmMatch[
            makeFeaturesContent[ Dynamic @ dmPrefCache ],
            Except[ _makeFeaturesContent ],
            "Features"
        ];

        (* Assemble the default settings and interface content into a grid layout: *)
        content = Grid[
            {
                { defaultSettingsContent },
                { Spacer[ 1 ]            },
                { Spacer[ 1 ]            },
                { instructionsLabel      },
                { instructionsContent    },
                { Spacer[ 1 ]            },
                { interfaceLabel         },
                { interfaceContent       },
                { Spacer[ 1 ]            },
                { Spacer[ 1 ]            },
                { featuresLabel          },
                { featuresContent        }
            },
            Alignment -> { Left, Baseline },
            Dividers  -> { False, { 3 -> True, 6 -> True, 10 -> True } },
            ItemSize  -> { Fit, Automatic },
            Spacings  -> { 0, 0.7 }
        ];


        Pane[
            content,
            FrameMargins -> { { 8, 8 }, { 13, 13 } },
            Spacings     -> { 0, 1.5 }
        ]
    ],
    throwInternalFailure
];

createNotebookSettingsPanel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeDefaultSettingsContent*)
makeDefaultSettingsContent // beginDefinition;

Attributes[ makeDefaultSettingsContent ] = { HoldAll };

makeDefaultSettingsContent[ dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Enclose[
    Module[ { assistanceCheckbox, personaSelector, modelSelector, temperatureInput, openAICompletionURLInput },
        (* Checkbox to enable automatic assistance for normal shift-enter evaluations: *)
        (* assistanceCheckbox = ConfirmMatch[ makeAssistanceCheckbox[ Dynamic @ dmPrefCache ], _Style|Nothing, "AssistanceCheckbox" ]; *)
        (* The personaSelector is a pop-up menu for selecting the default persona: *)
        personaSelector = makePersonaSelector[ Dynamic @ dmPrefCache ];
        (* The modelSelector is a dynamic module containing menus to select the service and model separately: *)
        modelSelector = makeModelSelector[ "Notebooks", dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ];
        (* The temperatureInput is an input field for setting the default 'temperature' for responses: *)
        temperatureInput = ConfirmMatch[ makeTemperatureInput[ Dynamic @ dmPrefCache ], _Style, "TemperatureInput" ];
        (* The openAICompletionURLInput is an input field for setting URL used for API calls to OpenAI: *)
        openAICompletionURLInput = ConfirmMatch[
            makeOpenAICompletionURLInput[ Dynamic @ dmPrefCache ],
            _Style|Nothing, (* Returns Nothing if we're relying on LLMServices for API requests *)
            "OpenAICompletionURLInput"
        ];

        (* Assemble the persona selector, model selector, and temperature slider into a grid layout: *)
        Grid[
            List /@ {
                (* assistanceCheckbox, *) (* hide this feature until it is fixed *)
                personaSelector,
                modelSelector,
                temperatureInput,
                openAICompletionURLInput
            },
            Alignment -> { Left, Baseline },
            Spacings  -> { 0, 0.7 }
        ]
    ],
    throwInternalFailure
];

makeDefaultSettingsContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makePersonaSelector*)
makePersonaSelector // beginDefinition;
makePersonaSelector[ Dynamic[ dmPrefCache_ ] ] := makePersonaSelector0[ Dynamic @ dmPrefCache ];
makePersonaSelector // endDefinition;

makePersonaSelector0 // beginDefinition;

(* Top-level function, calls the version with personas from GetPersonasAssociation *)
makePersonaSelector0[ Dynamic[ dmPrefCache_ ] ] :=
    makePersonaSelector0[ Dynamic @ dmPrefCache, GetPersonasAssociation[ "IncludeHidden" -> False ] ];

(* Overload of makePersonaSelector0 that takes an Association of personas,
   converts it to a list of labels for PopupMenu *)
makePersonaSelector0[ Dynamic[ dmPrefCache_ ], personas_Association? AssociationQ ] :=
    makePersonaSelector0[ Dynamic @ dmPrefCache, KeyValueMap[ personaPopupLabel, personas ] ];

(* Overload of makePersonaSelector0 that takes a list of rules where each rule is a string to an association,
   creates a PopupMenu with this list *)
makePersonaSelector0[ Dynamic[ dmPrefCache_ ], personas: { (_String -> _).. } ] :=
    highlightControl[
        Row @ {
            tr[ "PreferencesContentPersonaLabel" ],
            Spacer[ 3 ],
            prefsPopupMenu[
                Function[ dmPrefCache[ "LLMEvaluator" ] = CurrentChatSettings[ $FrontEnd, "LLMEvaluator" ] = # ],
                personas,
                Hold @ Lookup[ dmPrefCache, "LLMEvaluator" ],
                MenuStyle -> { "controlText", FontColor -> color @ "Gray0_100" }
            ]
        },
        "Notebooks",
        "LLMEvaluator"
    ];

makePersonaSelector0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*personaPopupLabel*)
personaPopupLabel // beginDefinition;

personaPopupLabel[ name_String, persona_Association ] := popupValue[
    name,
    personaDisplayName[ name, persona ],
    getPersonaMenuIcon[ persona, "Full" ]
];

personaPopupLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeModelSelector*)
makeModelSelector // beginDefinition;

Attributes[ makeModelSelector ] = { HoldRest };

(* The preferences dialog evaluates this outside of catchTop. Without catchTop here, an internal failure from
   $availableServices would be returned instead of thrown, then buried inside of a second failure: *)
makeModelSelector[ type_String, heldRest__ ] := catchTop @ makeModelSelector0[ type, heldRest ];

makeModelSelector // endDefinition;


makeModelSelector0 // beginDefinition;

Attributes[ makeModelSelector0 ] = { HoldRest };

makeModelSelector0[ type_String, dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Enclose[
    makeModelSelector0[
        {
            type,
            <|
                (* An invalid value would leave this association unevaluated, which hides the value in failure reports.
                   In 15.0, the kernel also wouldn't evaluate it again, so this would fail until a kernel restart: *)
                ConfirmBy[ $availableServices, AssociationQ, "AvailableServices" ],
                "LLMKit" -> <|
                    "Service" -> "Wolfram AI Access",
                    (* CLOUD-27832: ImageSizeAction doesn't work, so resize Graphics before displaying it. This change does not affect Desktop. *)
                    "Icon" -> Replace[ chatbookExpression[ "llmkit-dialog-sm" ], RawBoxes[ a_[ b___, ImageSize -> _, c___ ] ] :> RawBoxes[ a[ b, ImageSize -> { 21, 21 }, c ] ] ]
                |>
            |>
        },
        dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector
    ],
    throwInternalFailure
];

makeModelSelector0[ { type_String, services_Association? AssociationQ }, dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Enclose[
    With[ { highlight = highlightControl[ Row @ { #1, Spacer[ 1 ], #2 }, "Notebooks", #3 ] & },

        highlightControl[
            Row @
                If[ MatchQ[ type, "Cloud" | "Notebooks" ],
                    {
                        highlight[ tr[ "PreferencesContentLLMServiceLabel" ], Dynamic @ serviceSelector, "ModelService" ],
                        Spacer[ 5 ],
                        highlight[
                            Dynamic[ If[ service === "LLMKit", "", tr[ "PreferencesContentModelLabel" ] ] ],
                            Dynamic[ If[ service === "LLMKit", "",
                                If[ state === "Loading" || MatchQ[ modelNameSelector, _Symbol ], $loadingPopupMenu, modelNameSelector ] ],
                                TrackedSymbols :> { service, state, modelNameSelector }
                            ],
                            "ModelName"
                        ]
                    },
                    {
                        Dynamic[ dmPrefCache[ "Model" ]; serviceSelector ],
                        Spacer[ 24 ],
                        Dynamic[ If[ service === "LLMKit", "", tr[ "PreferencesContentModelLabelAlt" ] ] ],
                        Spacer[ 7 ],
                        Dynamic[
                            If[ state === "Loading" || MatchQ[ modelNameSelector, _Symbol ], $loadingPopupMenu, modelNameSelector ],
                            TrackedSymbols :> { service, state, modelNameSelector }
                        ]
                    }
                ],
            "Notebooks",
            "Model"
        ]

    ],
    throwInternalFailure
];

makeModelSelector0[ failure: HoldPattern @ Failure[ LLMServices`LLMServiceInformation, ___ ] ] :=
    Pane[ failure, ImageSize -> { Scaled[ 0.922 ], Automatic } ];

makeModelSelector0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeServiceSelector*)
makeServiceSelector // beginDefinition;

Attributes[ makeServiceSelector ] = { HoldRest };

(* The PopupMenu setter is a synchronous preemptive evaluation that blocks the front end, so it only makes cheap
   assignments. The model list download and settings writes happen in the asynchronous DynamicWrapper instead. *)
makeServiceSelector[ services_, dmPrefCache_, service_, model_, modelNameSelector_, state_ ] :=
    DynamicModule[ { pending = None },
        DynamicWrapper[
            PopupMenu[
                Dynamic[
                    Replace[ pending, Except[ _String ] :> extractServiceName @ Lookup[ dmPrefCache, "Model" ] ],
                    Function[ serviceSelectSetter[ #, service, state, pending ] ],
                    TrackedSymbols :> { pending, dmPrefCache }
                ],
                (* ensure LLMKit is first in the popup followed by a delimiter *)
                Replace[
                    KeyValueMap[
                        popupValue[ #1, #2[ "Service" ], #2[ "Icon" ] ] &,
                        DeleteCases[ services, KeyValuePattern[ "Hidden" -> True ] ]
                    ],
                    { a___, b:("LLMKit" -> _), c___ } :> { b, Delimiter, a, c } ]
            ],
            (* Each evaluation handles at most one selection. Only the setter sets pending to a string, so a new pass
               needs a new user selection. If the user picks a different service while this one is loading, pending
               is left as is: the change to the tracked symbol makes the front end evaluate this again for it. *)
            If[ StringQ @ pending,
                With[ { selected = pending },
                    serviceSelectCallback[ selected, dmPrefCache, service, model, modelNameSelector, state ];
                    If[ pending === selected, pending = None ]
                ]
            ],
            SynchronousUpdating -> False,
            TrackedSymbols      :> { pending }
        ]
    ];

makeServiceSelector // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serviceSelectSetter*)
serviceSelectSetter // beginDefinition;

Attributes[ serviceSelectSetter ] = { HoldRest };

serviceSelectSetter[ selected_String, service_, state_, pending_ ] := catchAlways[
    service = selected;
    If[ ! modelListCachedQ @ selected, state = "Loading" ];
    pending = selected;
];

serviceSelectSetter // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*serviceSelectCallback*)
serviceSelectCallback // beginDefinition;

Attributes[ serviceSelectCallback ] = { HoldRest };

serviceSelectCallback[
    selected_String, (* The value chosen via PopupMenu *)dmPrefCache_, service_, model_, modelNameSelector_, state_ ] := catchAlways[
    service = selected;

    (* Switch model name selector to loading view: *)
    If[ ! modelListCachedQ @ selected, state = "Loading" ];

    (* Now that a new service has been selected, switch the model name to a previously used value for this service
       if available. If service has not been chosen before, determine the initial model from the registered service. *)
    model = getServiceDefaultModel[ Dynamic @ dmPrefCache, selected ];

    (* Store the service/model in FE settings: *)
    dmPrefCache[ "Model" ] = CurrentChatSettings[ $FrontEnd, "Model" ] = <| "Service" -> service, "Name" -> model |>;

    (* Finish loading the model name selector: *)
    If[ state === "Loading",
            modelNameSelector = makeModelNameSelector[ dmPrefCache, service, model, modelNameSelector, state ];
            state = "Loaded",
        modelNameSelector = makeModelNameSelector[ dmPrefCache, service, model, modelNameSelector, state ]
    ]
];

serviceSelectCallback // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*makeModelNameSelector*)
makeModelNameSelector // beginDefinition;

Attributes[ makeModelNameSelector ] = { HoldAll };

makeModelNameSelector[ dmPrefCache_, service_, model_, modelNameSelector_, state_ ] := Enclose[
    Catch @ Module[ { models, current, items },

        ensureServiceName[ service, Dynamic @ dmPrefCache ];
        ConfirmAssert[ StringQ @ service, "ServiceName" ];

        If[ service === "LLMKit", Throw @ "" ];

        models = ConfirmMatch[
            Block[ { $allowConnectionDialog = False }, getServiceModelList @ service ],
            { __Association } | Missing[ "NotConnected" ] | Missing[ "NoModelList" ],
            "ServiceModelList"
        ];

        (* TODO:
               If the underlying ServiceExecute in getServiceModelList fails (e.g. due to API issues), it currently
               returns Missing["NoModelList"]. It might be better to have it return an appropriate Failure[...] instead.
               In this case, we would want to indicate to the user that the service is not available, rather than
               falling back to the input field method.
        *)

        If[ models === Missing[ "NotConnected" ],
            Throw @ serviceConnectButton[
                Dynamic @ dmPrefCache,
                Dynamic @ service,
                Dynamic @ model,
                Dynamic @ modelNameSelector,
                Dynamic @ state
            ]
        ];

        If[ models === Missing[ "NoModelList" ],
            Throw @ modelNameInputField[
                Dynamic @ dmPrefCache,
                Dynamic @ service,
                Dynamic @ model,
                Dynamic @ modelNameSelector,
                Dynamic @ state
            ]
        ];

        (* Building the selector must never write settings, so a stored model name that the service doesn't list
           (fine-tuned, custom endpoint, set in code) is shown as an extra entry instead of being replaced: *)
        current = extractModelName @ Lookup[ dmPrefCache, "Model" ];
        items   = Block[ { $noIcons = TrueQ @ $cloudNotebooks },
            Map[ popupValue[ #[ "Name" ], #[ "DisplayName" ], #[ "Icon" ] ] &, models ]
        ];

        Which[
            StringQ @ current && ! MemberQ[ models, KeyValuePattern[ "Name" -> current ] ],
                items = Join[ { popupValue @ current, Delimiter }, items ],
            ! StringQ @ current,
                items = Join[ { Automatic -> tr[ "Automatic" ], Delimiter }, items ]
        ];

        PopupMenu[
            Dynamic[
                extractModelName @ Lookup[ dmPrefCache, "Model" ],
                Function[
                    If[ StringQ @ #, modelSelectCallback[ #, dmPrefCache, service, model ] ]
                ]
            ],
            items,
            ImageSize -> Automatic
        ]
    ],
    throwInternalFailure
];

makeModelNameSelector // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*modelNameInputField*)
modelNameInputField // beginDefinition;

modelNameInputField[ Dynamic[ dmPrefCache_ ], Dynamic[ service_ ], Dynamic[ model_ ], Dynamic[ modelNameSelector_ ], Dynamic[ state_ ] ] :=
    prefsInputField[
        None,
        Function[
            dmPrefCache[ "Model" ] = CurrentChatSettings[ $FrontEnd, "Model" ] = #;
            modelSelectCallback[ #, dmPrefCache, service, model ]
        ],
        String,
        Hold @ Replace[ extractModelName @ Lookup[ dmPrefCache, "Model" ], Except[ _String ] :> "" ],
        ImageSize -> { 200, Automatic }
    ];

modelNameInputField // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsection::Closed:: *)
(*serviceConnectButton*)
serviceConnectButton // beginDefinition;

serviceConnectButton[
    Dynamic[ dmPrefCache_ ],
    Dynamic[ service_ ],
    Dynamic[ model_ ],
    Dynamic[ modelNameSelector_ ],
    Dynamic[ state_ ]
] :=
    Button[
        tr[ "PreferencesContentServiceConnectButton" ],
        Needs[ "Wolfram`LLMFunctions`" -> None ];
        Replace[
            Quiet[
                Wolfram`LLMFunctions`APIs`Common`ConnectToService @ service
            ],
            _ServiceObject :> (
                (* The service was just connected, so a recently cached failure no longer applies: *)
                clearNoModelListCache @ service;
                If[ ListQ @ getServiceModelList @ service,
                    serviceSelectCallback[ service, dmPrefCache, service, model, modelNameSelector, state ]
                ]
            )
        ],
        Method -> "Queued"
    ];

serviceConnectButton // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*modelSelectCallback*)
modelSelectCallback // beginDefinition;

Attributes[ modelSelectCallback ] = { HoldRest };

modelSelectCallback[ selected_String(* The value chosen via PopupMenu *), dmPrefCache_, service_, model_ ] := catchAlways @ Enclose[

    ensureServiceName[ service, Dynamic @ dmPrefCache ];
    ConfirmAssert[ StringQ @ service, "ServiceName" ];

    (* LLMKit does not have a model selector, so we always use Automatic for this service: *)
    model = If[ MatchQ[ service, "LLMKit"|"Wolfram"|"Wolfram LLM Kit"|"Wolfram AI Services"|"Wolfram AI Access" ], Automatic, selected ];

    (* Store the service/model in FE settings: *)
    dmPrefCache[ "Model" ] = CurrentChatSettings[ $FrontEnd, "Model" ] = <| "Service" -> service, "Name" -> model |>;

    (* Remember the selected model for the given service, so it will be automatically chosen
       when choosing this service again: *)
    dmPrefCache[ "ServiceDefaultModel" ] = CurrentChatSettings[ $FrontEnd, "ServiceDefaultModel" ] = Append[
        Replace[ Lookup[ dmPrefCache, "ServiceDefaultModel" ], Except[ _? AssociationQ ] :> <| |> ],
        service -> model
    ];
    ,
    throwInternalFailure
];

modelSelectCallback // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeAssistanceCheckbox*)
makeAssistanceCheckbox // beginDefinition;

makeAssistanceCheckbox[ Dynamic[ dmPrefCache_ ] ] :=
    If[ TrueQ @ $cloudNotebooks,
        Nothing,
        highlightControl[
            prefsCheckbox[
                Function[ dmPrefCache[ "Assistance" ] = CurrentChatSettings[ $FrontEnd, "Assistance" ] = # ],
                infoTooltip[
                    tr[ "PreferencesContentEnableAssistanceLabel" ],
                    tr[ "PreferencesContentEnableAssistanceTooltip" ]
                ],
                Hold @ TrueQ @ Lookup[ dmPrefCache, "Assistance" ]
            ],
            "Notebooks",
            "Assistance"
        ]
    ];

makeAssistanceCheckbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeTemperatureInput*)
makeTemperatureInput // beginDefinition;

makeTemperatureInput[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    prefsInputField[
        tr[ "PreferencesContentTemperatureLabel" ],
        Function[ dmPrefCache[ "Temperature" ] = CurrentChatSettings[ $FrontEnd, "Temperature" ] = # ],
        Number,
        Hold @ Lookup[ dmPrefCache, "Temperature" ],
        ImageSize -> { 50, Automatic }
    ],
    "Notebooks",
    "Temperature"
];

makeTemperatureInput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeOpenAICompletionURLInput*)
makeOpenAICompletionURLInput // beginDefinition;

makeOpenAICompletionURLInput[ Dynamic[ dmPrefCache_ ] ] :=
    makeOpenAICompletionURLInput[ Dynamic @ dmPrefCache, $useLLMServices ];

makeOpenAICompletionURLInput[ _, True ] :=
    Nothing;

makeOpenAICompletionURLInput[ Dynamic[ dmPrefCache_ ], False ] := highlightControl[
    prefsInputField[
        tr[ "PreferencesContentOpenAICompletionURLLabel" ],
        Function[ dmPrefCache[ "OpenAIAPICompletionURL" ] = CurrentChatSettings[ $FrontEnd, "OpenAIAPICompletionURL" ] = # ],
        String,
        Hold @ Lookup[ dmPrefCache, "OpenAIAPICompletionURL" ],
        ImageSize -> { 200, Automatic }
    ],
    "Notebooks",
    "OpenAIAPICompletionURL"
];

makeOpenAICompletionURLInput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeInstructionsContent*)
makeInstructionsContent // beginDefinition;

makeInstructionsContent[ Dynamic[ dmPrefCache_ ] ] :=
    DynamicModule[ { initialText, currentText, modified },
        Column[
            {
                tr[ "PreferencesContentInstructionsDescription" ],
                EventHandler[
                    Pane[
                        prefsInputField[
                            None,
                            Function[
                                currentText = If[ # === "", Null, # ];
                                modified = currentText =!= initialText;
                            ],
                            String,
                            Hold[
                                initialText = Replace[
                                    Lookup[ dmPrefCache, "UserInstructions" ],
                                    "" | Except[ _String ] -> Null
                                ];
                                currentText = initialText;
                                modified = False;
                                initialText
                            ],
                            ContinuousAction -> True,
                            FieldHint        -> tr[ "PreferencesContentInstructionsHint" ],
                            ImageSize        -> { Scaled[ 1 ], Automatic },
                            BaseStyle        -> {
                                "controlText",
                                AutoSpacing -> False,
                                FontColor   -> color @ "Gray0_100",
                                FontSize    -> 13
                            }
                        ],
                        AppearanceElements -> { },
                        FrameMargins       -> { { 0, 0 }, { 0, 0 } },
                        ImageSize          -> { Scaled[ 1 ], UpTo[ 200 ] },
                        ImageMargins       -> 0,
                        Scrollbars         -> { Automatic, Automatic }
                    ],
                    { "ReturnKeyDown" :> FrontEndExecute @ { NotebookWrite[ InputNotebook[ ], "\n", After ] } }
                ],
                PaneSelector[
                    {
                        True -> ChoiceButtons[
                            {
                                tr[ "SaveChangesButton" ],
                                tr[ "CancelButton" ]
                            },
                            {
                                dmPrefCache[ "UserInstructions" ] = CurrentChatSettings[ $FrontEnd, "UserInstructions" ] =
                                    If[ StringQ @ currentText && StringTrim @ currentText =!= "",
                                        currentText,
                                        Inherited
                                    ];

                                initialText = currentText;
                                modified    = False;
                                ,
                                currentText = initialText;
                                modified    = False;
                            }
                        ],
                        False -> Spacer[ 1 ]
                    },
                    Dynamic @ modified,
                    ImageSize -> Automatic
                ]
            },
            BaseStyle -> { LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } }
        ]
    ];

makeInstructionsContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeInterfaceContent*)
makeInterfaceContent // beginDefinition;

makeInterfaceContent[ Dynamic[ dmPrefCache_ ] ] := Enclose[
    Module[ { formatCheckbox, includeHistory, chatHistoryLength, mergeMessages },

        formatCheckbox    = ConfirmMatch[ makeFormatCheckbox[ Dynamic @ dmPrefCache ]        , _Style, "FormatCheckbox"    ];
        includeHistory    = ConfirmMatch[ makeIncludeHistoryCheckbox[ Dynamic @ dmPrefCache ], _Style, "ChatHistory"       ];
        chatHistoryLength = ConfirmMatch[ makeChatHistoryLengthInput[ Dynamic @ dmPrefCache ], _Style, "ChatHistoryLength" ];
        mergeMessages     = ConfirmMatch[ makeMergeMessagesCheckbox[ Dynamic @ dmPrefCache ] , _Style, "MergeMessages"     ];

        Grid[
            {
                { formatCheckbox    },
                { includeHistory    },
                { chatHistoryLength },
                { mergeMessages     }
            },
            Alignment -> { Left, Baseline },
            Spacings  -> { 0, 0.7 }
        ]
    ],
    throwInternalFailure
];

makeInterfaceContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeFormatCheckbox*)
makeFormatCheckbox // beginDefinition;

makeFormatCheckbox[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    prefsCheckbox[
        Function[ dmPrefCache[ "AutoFormat" ] = CurrentChatSettings[ $FrontEnd, "AutoFormat" ] = # ],
        tr[ "PreferencesContentFormatOutputLabel" ],
        Hold @ TrueQ @ Lookup[ dmPrefCache, "AutoFormat" ]
    ],
    "Notebooks",
    "AutoFormat"
];

makeFormatCheckbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeIncludeHistoryCheckbox*)
makeIncludeHistoryCheckbox // beginDefinition;

makeIncludeHistoryCheckbox[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    prefsCheckbox[
        Function[ dmPrefCache[ "IncludeHistory" ] = CurrentChatSettings[ $FrontEnd, "IncludeHistory" ] = # ],
        infoTooltip[ tr[ "PreferencesContentIncludeHistoryLabel" ], tr[ "PreferencesContentIncludeHistoryTooltip" ] ],
        Hold @ MatchQ[ Lookup[ dmPrefCache, "IncludeHistory" ], True|Automatic ]
    ],
    "Notebooks",
    "IncludeHistory"
];

makeIncludeHistoryCheckbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeChatHistoryLengthInput*)
makeChatHistoryLengthInput // beginDefinition;

makeChatHistoryLengthInput[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    infoTooltip[
        prefsInputField[
            tr[ "PreferencesContentHistoryLengthLabel" ],
            Function[
                If[ NumberQ @ # && NonNegative @ #,
                    dmPrefCache[ "ChatHistoryLength" ] = CurrentChatSettings[ $FrontEnd, "ChatHistoryLength" ] = Floor[ # ]
                ]
            ],
            Number,
            Hold @ Lookup[ dmPrefCache, "ChatHistoryLength" ], (* initial value *)
            ImageSize -> { 50, Automatic }
        ],
        tr[ "PreferencesContentHistoryLengthTooltip" ]
    ],
    "Notebooks",
    "ChatHistoryLength"
];

makeChatHistoryLengthInput // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMergeMessagesCheckbox*)
makeMergeMessagesCheckbox // beginDefinition;

makeMergeMessagesCheckbox[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    prefsCheckbox[
        Function[ dmPrefCache[ "MergeMessages" ] = CurrentChatSettings[ $FrontEnd, "MergeMessages" ] = # ],
        infoTooltip[ tr[ "PreferencesContentMergeChatLabel" ], tr[ "PreferencesContentMergeChatTooltip" ] ],
        Hold @ MatchQ[ Lookup[ dmPrefCache, "MergeMessages" ], True|Automatic ]
    ],
    "Notebooks",
    "MergeMessages"
];

makeMergeMessagesCheckbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeFeaturesContent*)
makeFeaturesContent // beginDefinition;

makeFeaturesContent[ Dynamic[ dmPrefCache_ ] ] := Enclose[
    Module[ { multimodal, toolsEnabled, toolFrequency, notebookEditing, autoApplyEdits },

        multimodal      = ConfirmMatch[ makeMultimodalMenu[ Dynamic @ dmPrefCache ]           , _Style, "Multimodal"    ];
        toolsEnabled    = ConfirmMatch[ makeToolsEnabledMenu[ Dynamic @ dmPrefCache ]         , _Style, "ToolsEnabled"  ];
        toolFrequency   = ConfirmMatch[ makeToolCallFrequencySelector[ Dynamic @ dmPrefCache ], _Style, "ToolFrequency" ];
        notebookEditing = ConfirmMatch[
            makeNotebookEditingCheckbox[ Dynamic @ dmPrefCache ],
            _Style|Nothing,
            "NotebookEditing"
        ];
        autoApplyEdits = ConfirmMatch[
            makeAutoApplyNotebookEditsCheckbox[ Dynamic @ dmPrefCache ],
            _Style|Nothing,
            "AutoApplyNotebookEdits"
        ];

        Grid[
            List /@ { multimodal, toolsEnabled, toolFrequency, notebookEditing, autoApplyEdits },
            Alignment -> { Left, Baseline },
            Spacings  -> { 0, 0.7 }
        ]
    ],
    throwInternalFailure
];

makeFeaturesContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeMultimodalMenu*)
makeMultimodalMenu // beginDefinition;

makeMultimodalMenu[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    Grid[
        {
            {
                Style[ tr[ "PreferencesContentEnableMultimodalLabel" ], "leadinText", FontColor -> color @ "Gray0_100" ],
                prefsPopupMenu[
                    Function[ dmPrefCache[ "Multimodal" ] = CurrentChatSettings[ $FrontEnd, "Multimodal" ] = # ],
                    {
                        Automatic -> tr[ "EnabledByModel" ],
                        True      -> tr[ "EnabledAlways"  ],
                        False     -> tr[ "EnabledNever"   ]
                    },
                    Hold @ Replace[ Lookup[ dmPrefCache, "Multimodal" ], Except[ Automatic|True|False ] -> Automatic ],
                    MenuStyle -> { "controlText", FontColor -> color @ "Gray0_100" }
                ]
            }
        },
        Alignment -> { Left, Baseline },
        Spacings  -> 0.5
    ],
    "Notebooks",
    "Multimodal"
];

makeMultimodalMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolsEnabledMenu*)
makeToolsEnabledMenu // beginDefinition;

makeToolsEnabledMenu[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    Grid[
        {
            {
                Style[ tr[ "PreferencesContentEnableTools" ], "leadinText", FontColor -> color @ "Gray0_100" ],
                prefsPopupMenu[
                    Function[ dmPrefCache[ "ToolsEnabled" ] = CurrentChatSettings[ $FrontEnd, "ToolsEnabled" ] = # ],
                    {
                        Automatic -> tr[ "EnabledByModel" ],
                        True      -> tr[ "EnabledAlways"  ],
                        False     -> tr[ "EnabledNever"   ]
                    },
                    Hold @ Replace[ Lookup[ dmPrefCache, "ToolsEnabled" ], Except[ Automatic|True|False ] -> Automatic ],
                    MenuStyle -> { "controlText", FontColor -> color @ "Gray0_100" }
                ]
            }
        },
        Alignment        -> { Left, Baseline },
        BaselinePosition -> 1,
        Spacings         -> 0.5
    ],
    "Notebooks",
    "ToolsEnabled"
];

makeToolsEnabledMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeToolCallFrequencySelector*)
makeToolCallFrequencySelector // beginDefinition;

makeToolCallFrequencySelector[ Dynamic[ dmPrefCache_ ] ] := highlightControl[
    DynamicModule[ { type, frequency },
        Grid[
            {
                {
                    Style[ tr[ "PreferencesContentToolCallFrequency" ], "leadinText", FontColor -> color @ "Gray0_100" ],
                    PopupMenu[
                        Dynamic[
                            type,
                            Function[
                                If[ # === Automatic
                                    ,
                                    type = Automatic;
                                    dmPrefCache[ "ToolCallFrequency" ] = CurrentChatSettings[ $FrontEnd, "ToolCallFrequency" ] = Automatic
                                    ,
                                    type = "Custom";
                                    dmPrefCache[ "ToolCallFrequency" ] = CurrentChatSettings[ $FrontEnd, "ToolCallFrequency" ] = 0.5
                                ]
                            ]
                        ],
                        {
                            Automatic -> tr[ "Automatic" ],
                            "Custom"  -> tr[ "Custom"    ]
                        },
                        MenuStyle -> { "controlText", FontColor -> color @ "Gray0_100" }
                    ],
                    PaneSelector[
                        {
                            Automatic -> "",
                            "Custom" -> Grid[
                                {
                                    {
                                        Spacer[ 5 ],
                                        Style[ tr[ "Rare" ], "defaultSubtext" ],
                                        Slider[
                                            Dynamic[
                                                frequency,
                                                {
                                                    Function[ frequency = # ],
                                                    Function[
                                                        dmPrefCache[ "ToolCallFrequency" ] = CurrentChatSettings[ $FrontEnd, "ToolCallFrequency" ] = #;
                                                        frequency = #
                                                    ]
                                                }
                                            ],
                                            ImageSize -> { 100, Automatic }
                                        ],
                                        Style[ tr[ "Often" ], "defaultSubtext" ]
                                    }
                                },
                                Spacings -> { 0.4, 0.7 }
                            ]
                        },
                        Dynamic[ type ],
                        ImageSize -> Automatic
                    ]
                }
            },
            Alignment        -> { Left, Baseline },
            BaselinePosition -> 1,
            Spacings         -> 0.5
        ],
        Initialization :>
            With[ { val = Lookup[ dmPrefCache, "ToolCallFrequency" ] },
                type      = If[ NumberQ @ val, "Custom", Automatic ];
                frequency = If[ NumberQ @ val, val, 0.5 ];
            ]
    ],
    "Notebooks",
    "ToolCallFrequency"
];

makeToolCallFrequencySelector // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeNotebookEditingCheckbox*)
makeNotebookEditingCheckbox // beginDefinition;

(* The notebook tools of the sidebar and the Notebook Assistant window ("NotebookEditing" in Tools/NotebookTools.wl),
   which the cloud doesn't have. Checked by default, except where notebook editing is a preview: *)
makeNotebookEditingCheckbox[ Dynamic[ dmPrefCache_ ] ] :=
    If[ TrueQ @ $cloudNotebooks,
        Nothing,
        highlightControl[
            prefsCheckbox[
                Function[ dmPrefCache[ "NotebookEditing" ] = CurrentChatSettings[ $FrontEnd, "NotebookEditing" ] = # ],
                infoTooltip[
                    notebookEditingLabel @ Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ[ ],
                    tr[ "PreferencesContentNotebookEditingTooltip" ]
                ],
                Hold @ Wolfram`Chatbook`Tools`NotebookTools`notebookEditingQ @ Lookup[ dmPrefCache, "NotebookEditing" ]
            ],
            "Notebooks",
            "NotebookEditing"
        ]
    ];

makeNotebookEditingCheckbox // endDefinition;


notebookEditingLabel // beginDefinition;

notebookEditingLabel[ False ] := tr[ "PreferencesContentNotebookEditingLabel" ];

notebookEditingLabel[ True ] := Row @ {
    tr[ "PreferencesContentNotebookEditingLabel" ],
    Spacer[ 5 ],
    Framed[
        Style[ tr[ "PreferencesContentPreview" ], FontColor -> color @ "Blue_3383AC_BDE4FF", FontSize -> 10 ],
        Background       -> color @ "Blue_E0F2FC_344858",
        BaselinePosition -> Baseline,
        FrameMargins     -> { { 4, 4 }, { 1, 1 } },
        FrameStyle       -> None,
        RoundingRadius   -> 3
    ]
};

notebookEditingLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeAutoApplyNotebookEditsCheckbox*)
makeAutoApplyNotebookEditsCheckbox // beginDefinition;

(* Whether the AI Assistant's notebook edits wait for the user ("AutoApplyNotebookEdits", autoApplyEditsQ in
   Tools/NotebookTools.wl). The menu of the edits can stop asking for every notebook or for the session, which this
   checkbox shows, and checking it asks again in both. A notebook's own value is in its Advanced Settings (UI.wl). Not
   in the cloud, which doesn't have the notebook tools. It has no effect while the checkbox above is off, and is disabled
   then, with a dimmed label (on Linux, the box itself looks the same). *)
makeAutoApplyNotebookEditsCheckbox[ Dynamic[ dmPrefCache_ ] ] :=
    If[ TrueQ @ $cloudNotebooks,
        Nothing,
        highlightControl[
            prefsCheckbox[
                Function[ dmPrefCache[ "AutoApplyNotebookEdits" ] = askBeforeEdits @ # ],
                infoTooltip[
                    Style[
                        tr[ "PreferencesContentAutoApplyNotebookEditsLabel" ],
                        FontOpacity -> Dynamic @ FEPrivate`If[ FrontEnd`CurrentValue[ Enabled ], 1, 0.5 ]
                    ],
                    tr[ "PreferencesContentAutoApplyNotebookEditsTooltip" ]
                ],
                Hold[ ! TrueQ @ CurrentChatSettings[ $FrontEndSession, "AutoApplyNotebookEdits" ] ],
                (* Not True, which would also enable it where the whole panel is disabled (disabledAIOverlay): *)
                Enabled -> Dynamic[
                    If[ Wolfram`Chatbook`Tools`NotebookTools`notebookEditingQ @ Lookup[ dmPrefCache, "NotebookEditing" ],
                        Automatic,
                        False
                    ],
                    TrackedSymbols :> { dmPrefCache }
                ]
            ],
            "Notebooks",
            "AutoApplyNotebookEdits"
        ]
    ];

makeAutoApplyNotebookEditsCheckbox // endDefinition;


(* Sets the setting for the checkbox, and gives the value for $FrontEnd *)
askBeforeEdits // beginDefinition;

askBeforeEdits[ True ] := (
    CurrentChatSettings[ $FrontEndSession, "AutoApplyNotebookEdits" ] =.;
    CurrentChatSettings[ $FrontEnd, "AutoApplyNotebookEdits" ] =.;
    Automatic
);

askBeforeEdits[ False ] := (CurrentChatSettings[ $FrontEnd, "AutoApplyNotebookEdits" ] = True; True);

askBeforeEdits // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Services*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*servicesSettingsPanel*)
servicesSettingsPanel // beginDefinition;

Attributes[ servicesSettingsPanel ] = { HoldAll };

servicesSettingsPanel[ dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Catch[
    disabledAIOverlay[
        servicesSettingsPanel0[ dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ],
        localAIOnly[ ]
    ]
    ,
    $servicesSettingsTag
];

servicesSettingsPanel // endDefinition;

servicesSettingsPanel0 // beginDefinition;

Attributes[ servicesSettingsPanel0 ] = { HoldAll };

(* Deinitialization closes LLMKit's listener, for which LLMFunctions has no public function: *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
servicesSettingsPanel0[ dmPrefCache_, default_, service_, model_, state_, serviceSelector_, modelNameSelector_ ] := Enclose[
    Module[ { llmIcon, llmHelp, llmLabel, llmPanel, serviceCollapsibleSection, serviceGrid, settingsLabel, settings },

        llmLabel      = subsectionText @ tr[ "PreferencesContentLLMKitTitle" ];
        llmPanel      = LogChatTiming[ makeLLMPanel[ ], "PrefLLMPanel" ];
        serviceGrid   = LogChatTiming[ makeServiceGrid[ Dynamic @ dmPrefCache ], "PrefServiceGrid" ];
        settingsLabel = subsectionText @ tr[ "PreferencesContentDefaultService" ];
        settings      = LogChatTiming[
            (* ConfirmMatch[ *)
                makeModelSelector[ "Services", dmPrefCache, default, service, model, state, serviceSelector, modelNameSelector ](* ,
                _DynamicModule,
                "ServicesSettings"
            ] *),
            "PrefModelSelector"
        ];

        serviceCollapsibleSection =
            DynamicModule[ { Typeset`openQ = False },
                PaneSelector[
                    {
                        True ->
                            Grid[
                                {
                                    {
                                        EventHandler[
                                            PaneSelector[
                                                {
                                                    False -> subsectionText @ Grid[ { { tr[ "PreferencesContentService" ], "\:f443" } }, Alignment -> { Left, Baseline }, BaselinePosition -> { 1, 1 } ],
                                                    True -> subsectionText @ Grid[ { { tr[ "PreferencesContentService" ], "\:f449" } }, Alignment -> { Left, Baseline }, BaselinePosition -> { 1, 1 } ]
                                                },
                                                Dynamic[ CurrentValue[ "MouseOver" ] ],
                                                BaselinePosition -> Baseline,
                                                ImageSize -> Automatic ],
                                            "MouseClicked" :> ( Typeset`openQ = !Typeset`openQ ) ] },
                                    { serviceGrid }
                                },
                                Alignment -> { Left, Baseline },
                                BaselinePosition -> { 1, 1 } ],
                        False ->
                            EventHandler[
                                PaneSelector[
                                    {
                                        False -> subsectionText @ Grid[ { { tr[ "PreferencesContentService" ], "\:f442" } }, Alignment -> { Left, Baseline }, BaselinePosition -> { 1, 1 } ],
                                        True -> subsectionText @ Grid[ { { tr[ "PreferencesContentService" ], "\:f43b" } }, Alignment -> { Left, Baseline }, BaselinePosition -> { 1, 1 } ]
                                    },
                                    Dynamic[ CurrentValue[ "MouseOver" ] ],
                                    BaselinePosition -> Baseline,
                                    ImageSize -> Automatic ],
                                "MouseClicked" :> ( Typeset`openQ = !Typeset`openQ ) ] },
                    Dynamic @ Typeset`openQ,
                    BaselinePosition -> Baseline,
                    ImageSize        -> Automatic
                ],
                Initialization   :> None, (* needed for Deinitialization to run *)
                Deinitialization :>
                    If[ TrueQ[ Wolfram`LLMFunctions`Common`Private`$LastLLMKitRequest[ "ConnectionQ" ] ],
                        SessionSubmit @ Wolfram`LLMFunctions`Common`Private`teardownLLMListener[ ]
                    ]
            ];

        llmIcon = chatbookExpression[ "llmkit-dialog-sm" ];
        llmHelp = (* If this tooltip isn't meant to be a button, then use infoTooltip[llmLabel, text] *)
            Button[
                Tooltip[
                    NotebookTools`Mousedown[
                        Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "FEBitmaps", "ProductSelectorInfo" ][ #1, 14 ] ] ],
                        Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "FEBitmaps", "ProductSelectorInfo" ][ #2, 14 ] ] ],
                        Dynamic[ RawBoxes[ FEPrivate`FrontEndResource[ "FEBitmaps", "ProductSelectorInfo" ][ #3, 14 ] ] ]
                    ]&[
                        color @ "Gray54_71",
                        LightDarkSwitched[ GrayLevel[ 0.692 ], GrayLevel[ 0.5671 ] ],
                        color @ "Gray35_86"
                    ],
                    Pane[ tr[ "PreferencesContentLLMKitLearnMoreTooltip" ], ImageSize -> UpTo[ 274 ] ],
                    TooltipStyle -> {
                        Background       -> color @ "Gray94_20",
                        CellFrameColor   -> LightDarkSwitched[ GrayLevel[ 0.8196 ], GrayLevel[ 0.4265 ] ],
                        CellFrameMargins -> 5,
                        FontColor        -> color @ "Gray20_94",
                        FontFamily       -> "Roboto",
                        FontSize         -> 11 } ],
                Wolfram`LLMFunctions`Common`OpenLLMKitURL @ "Learn",
                Appearance       -> "Suppressed",
                BaselinePosition -> Baseline,
                Method           -> "Queued",
                ImageSize        -> Automatic ];

        Pane[
            Grid[
                {
                    { Grid[ { { llmIcon, llmLabel, llmHelp } }, Alignment -> { Left, Center } ] },
                    { llmPanel },
                    { serviceCollapsibleSection },
                    { settingsLabel },
                    { settings      }
                },
                Alignment -> { Left, Baseline },
                ItemSize  -> { Fit, Automatic },
                Spacings  -> { Automatic, { 0, 0.2, 1.43, 1.43, 0.5, 0 } }
            ],
            ImageMargins -> 8
        ]
    ],
    throwInternalFailure
];
(* :!CodeAnalysis::EndBlock:: *)

servicesSettingsPanel0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getServiceData*)
getServiceData // beginDefinition;

(* This check can't be a condition on its own definition, since a definition without arguments always comes first: *)
getServiceData[ ] := If[ llmRequestsAllowedQ[ ], getServiceData0[ ], $Failed ];

getServiceData // endDefinition;


getServiceData0 // beginDefinition;

getServiceData0[ ] := With[
    {
        rawData = withHiddenMessages @ ServiceExecute[ "LLMKit", "RawAccess", ProgressReporting -> False ]
    },
    If[ AssociationQ @ rawData && Lookup[ rawData, "data", False, AssociationQ ],
        rawData[ "data" ]
        ,
        $Failed
    ]
]

getServiceData0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeLLMPanel*)
makeLLMPanel // beginDefinition;

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::NoVariables::DynamicModule:: *)
makeLLMPanel[ ] :=
Module[ { retryButton, subscribeButton, username, signInButton, manageButton, upgradeToProOrResearchButton, upgradeToResearchButton },
    DynamicModule[ { Typeset`cachedUserData = None, Typeset`subscriptionLevel = None },
        subscribeButton =
            Button[
                redDialogButtonLabel[ tr[ "PreferencesContentLLMKitSubscribeButton" ], FrameMargins -> { { 17, 17 }, { 7, 7 } } ],
                If[ AssociationQ @ Typeset`cachedUserData, SystemOpen @ Lookup[ Typeset`cachedUserData, "buyNowUrl", "https://www.wolfram.com/notebook-assistant-llm-kit#pricing" ], Beep[ ] ],
                Appearance       -> "Suppressed",
                BaseStyle        -> "DialogTextCommon",
                BaselinePosition -> Baseline,
                Method           -> "Queued",
                ImageSize        -> Automatic ];

        username =
            PaneSelector[
                {
                    False -> "",
                    True ->
                        Grid[
                            { {
                                RawBoxes[ DynamicBox[ FEPrivate`FrontEndResource[ "FEBitmaps", "GenericUserIcon" ][ # ] ] ]&[
                                    color @ "Gray20_94"
                                ],
                                If[ $CloudEvaluation, Dynamic[ $CloudAccountName ], Dynamic[ FrontEnd`CurrentValue["WolframCloudFullUserName"] ] ] } },
                            Alignment -> { Left, Baseline },
                            BaseStyle -> { FontColor -> color @ "Gray20_94", FontSize -> 14 },
                            BaselinePosition -> { 1, 2 } ] },
                Dynamic[ $CloudUserID =!= None ],
                BaselinePosition -> Baseline,
                ImageSize        -> Automatic ];

        signInButton =
            Button[
                Style[
                    tr[ "PreferencesContentLLMKitSignInButton" ],
                    FontColor ->
                        Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                            color @ "Blue_55B1D8_5BA6C8",
                            color @ "Blue_008AC5_3FB9F9"
                        ]
                ],
                CloudConnect[ ];
                If[ $CloudUserID =!= None && Not @ AssociationQ @ Typeset`cachedUserData, Typeset`cachedUserData = getServiceData[ ] ],
                Appearance       -> "Suppressed",
                BaseStyle        -> "DialogTextCommon",
                BaselinePosition -> Baseline,
                ImageSize        -> Automatic,
                Method           -> "Queued" ];

        retryButton =
            Button[
                Style[
                    tr[ "Retry" ],
                    FontColor ->
                        Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                            color @ "Blue_55B1D8_5BA6C8",
                            color @ "Blue_008AC5_3FB9F9"
                        ]
                ],
                Typeset`cachedUserData = getServiceData[ ],
                Appearance       -> "Suppressed",
                BaseStyle        -> "DialogTextCommon",
                BaselinePosition -> Baseline,
                ImageSize        -> Automatic,
                Method           -> "Queued" ];

        manageButton =
            Button[
                Style[
                    tr[ "PreferencesContentLLMKitEnabledManage" ],
                    FontColor -> (Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                        color @ "Gray20_94",
                        color @ "Gray54_71" ])
                ],
                If[ AssociationQ @ Typeset`cachedUserData, SystemOpen @ Lookup[ Typeset`cachedUserData, "manageSubscriptionUrl", "https://account.wolfram.com/products" ], Beep[ ] ],
                Appearance -> "Suppressed",
                BaseStyle  -> "DialogTextCommon",
                Method     -> "Queued",
                ImageSize  -> Automatic ];

        upgradeToProOrResearchButton =
            Button[
                Style[
                    trTemplate[
                        "PreferencesContentLLMKitUpgradePro",
                        <|
                            "SubscriptionLevelPro"      -> Style[ "Pro",      FontWeight -> "Bold" ],
                            "SubscriptionLevelResearch" -> Style[ "Research", FontWeight -> "Bold" ]
                        |>
                    ],
                    FontColor -> (Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                        color @ "Gray20_94",
                        color @ "Gray54_71" ])
                ],
                If[ AssociationQ @ Typeset`cachedUserData, SystemOpen @ Lookup[ Typeset`cachedUserData, "upgradeUrl", "https://account.wolfram.com/manage/plan" ], Beep[ ] ],
                Appearance -> "Suppressed",
                BaseStyle  -> "DialogTextCommon",
                Method     -> "Queued",
                ImageSize  -> Automatic ];

        upgradeToResearchButton =
            Button[
                Style[
                    trTemplate[
                        "PreferencesContentLLMKitUpgradeResearch",
                        <| "SubscriptionLevelResearch" -> Style[ "Research", FontWeight -> "Bold" ] |>
                    ],
                    FontColor -> (Dynamic[ If[ CurrentValue[ "MouseOver" ], #1, #2 ] ]&[
                        color @ "Gray20_94",
                        color @ "Gray54_71" ])
                ],
                If[ AssociationQ @ Typeset`cachedUserData, SystemOpen @ Lookup[ Typeset`cachedUserData, "upgradeUrl", "https://account.wolfram.com/manage/plan" ], Beep[ ] ],
                Appearance -> "Suppressed",
                BaseStyle  -> "DialogTextCommon",
                Method     -> "Queued",
                ImageSize  -> Automatic ];

        Framed[
            Grid[
                {
                    {
                        PaneSelector[
                            {
                                (* We need to quickly check whether we have a subscription without the need for setting up a channel listener. *)
                                "Loading" ->
                                    DynamicWrapper[
                                        (* Display a progress indicator until LLMKit user data is set via initialization *)
                                        ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ]
                                        ,
                                        If[ Typeset`cachedUserData === None || FailureQ @ Typeset`cachedUserData, Typeset`cachedUserData = getServiceData[ ] ]
                                        ,
                                        SynchronousUpdating -> False
                                    ],
                                "Retry" ->
                                    Grid[
                                        {
                                            { tr[ "PreferencesContentLLMKitNoSubscription" ] },
                                            { retryButton }
                                        },
                                        Alignment        -> { Left, Baseline },
                                        BaseStyle        -> { "DialogText", FontColor -> color @ "Gray54_71", LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } },
                                        BaselinePosition -> { 1, 1 }
                                    ],
                                "NotCloudConnected" ->
                                    Grid[
                                        {
                                            { tr[ "PreferencesContentLLMKitSubscriptionRequired" ], SpanFromLeft, SpanFromLeft },
                                            { subscribeButton, tr[ "PreferencesContentLLMKitSignInOr" ], signInButton }
                                        },
                                        Alignment        -> { Left, Baseline },
                                        BaseStyle        -> { "DialogText", FontColor -> color @ "Gray54_71", LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } },
                                        BaselinePosition -> { 1, 1 }
                                    ],
                                "CloudConnectedButNotSubscribed" ->
                                    Grid[
                                        {
                                            { tr[ "PreferencesContentLLMKitNoSubscription" ] },
                                            { subscribeButton }
                                        },
                                        Alignment        -> { Left, Baseline },
                                        BaseStyle        -> { "DialogText", FontColor -> color @ "Gray54_71", LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } },
                                        BaselinePosition -> { 1, 1 }
                                    ],
                                "CloudConnectedAndSubscribed" ->
                                    DynamicModule[ { Typeset`display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] },
                                        With[ { mb = manageButton, urb = upgradeToResearchButton, uprb = upgradeToProOrResearchButton, progressColor = color @ "Gray85_39", titleColor = color @ "Gray20_94", fontColor = color @ "Gray54_71" },
                                            DynamicWrapper[
                                                Dynamic @ Typeset`display
                                                ,
                                                If[ Typeset`subscriptionLevel === None,
                                                    Typeset`display = ProgressIndicator[ Appearance -> { "Percolate", progressColor } ];
                                                    Typeset`subscriptionLevel = Lookup[ Typeset`cachedUserData, "accessLevel", "Basic" ];
                                                    Typeset`display =
                                                        Grid[
                                                            {
                                                                {
                                                                    chatbookExpression[ "CheckmarkGreen" ],
                                                                    Style[
                                                                        trTemplate[ "PreferencesContentLLMKitEnabledTitle", <| "SubscriptionLevel" -> Typeset`subscriptionLevel |> ],
                                                                        FontColor -> titleColor ] },
                                                                {
                                                                    "",
                                                                    Switch[ Sort @ Flatten @ Lookup[ Typeset`cachedUserData, "upgradeOptions", { }, Lookup[ #, "level", { } ]& ],
                                                                        { "Pro", "Research" }, uprb,
                                                                        { "Research" },        urb,
                                                                        { },                   mb,
                                                                        _,                     mb
                                                                    ]
                                                                }
                                                            },
                                                            Alignment        -> { Left, Baseline },
                                                            BaseStyle        -> { "DialogTextCommon", FontColor -> fontColor, LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } },
                                                            BaselinePosition -> { 1, 2 },
                                                            Spacings         -> { 0.25, 0.5 }
                                                        ];
                                                ]
                                                ,
                                                SynchronousUpdating -> False
                                            ]
                                        ]
                                    ]
                            },
                            Dynamic[
                                Which[
                                    $CloudUserID === None, Typeset`cachedUserData = None; Typeset`subscriptionLevel = None; "NotCloudConnected",
                                    FailureQ @ Typeset`cachedUserData, "Retry",
                                    !AssociationQ[ Typeset`cachedUserData ], "Loading",
                                    Lookup[ Typeset`cachedUserData, "userHasSubscription", False, TrueQ ], "CloudConnectedAndSubscribed",
                                    True, "CloudConnectedButNotSubscribed"
                                ]
                            ],
                            BaselinePosition -> Baseline,
                            ImageSize        -> Automatic ],
                        "",
                        username
                    }
                },
                Alignment -> { Left, Baseline },
                BaseStyle -> { LineIndent -> 0, LinebreakAdjustments -> { 1, 10, 1, 0, 10 } },
                ItemSize  -> { { Automatic, Fit, Automatic } },
                Spacings  -> { Automatic, 0.7 }
            ],
            Background     -> color @ "Gray100_10",
            FrameMargins   -> { { 15, 15 }, { 15, 10 } },
            FrameStyle     -> LightDarkSwitched[ GrayLevel[ 0.898 ], GrayLevel[ 0.2666 ] ],
            ImageSize      -> Scaled[ 1 ],
            RoundingRadius -> 3 ]
    ]
];
(* :!CodeAnalysis::EndBlock:: *)

makeLLMPanel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*makeServiceGrid*)
makeServiceGrid // beginDefinition;

makeServiceGrid[ Dynamic[ dmPrefCache_ ] ] :=
With[ { background = color @ "Gray100_10", divider = LightDarkSwitched[ GrayLevel[ 0.898 ], GrayLevel[ 0.2039 ] ] },
DynamicModule[ { display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] },
    Framed[
        Pane[
            Dynamic @ display,
            AppearanceElements -> { },
            FrameMargins -> 8,
            Scrollbars -> { False, Automatic },
            ImageSize -> { Scaled[ 1 ], UpTo[ 150 ] }
        ],
        Background -> background,
        FrameMargins -> 0,
        FrameStyle -> color @ "Gray90_33",
        ImageSize -> Scaled[ 1 ],
        RoundingRadius -> 3
    ],
    Initialization :> (display =
        Grid[
            KeyValueMap[ makeServiceGridRow[ Dynamic @ dmPrefCache, #1, #2 ]&, DeleteCases[ $availableServices, KeyValuePattern[ "Hidden" -> True ] ] ],
            Alignment  -> { Left, Baseline },
            Background -> { { }, { { background } } },
            ItemSize   -> { { Automatic, Automatic, Scaled[ 0.3 ], Fit, Automatic }, Automatic },
            Dividers   -> { { }, { False, { True }, False } },
            FrameStyle -> divider,
            Spacings   -> { Automatic, 0.7 }
        ]
    ),
    SynchronousInitialization -> False
]
]

makeServiceGrid // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeServiceGridRow*)
makeServiceGridRow // beginDefinition;

makeServiceGridRow[ Dynamic[ dmPrefCache_ ], name_String, data_Association ] := {
    makeServiceAuthenticationDisplay[ Dynamic @ dmPrefCache, name, resizeMenuIcon @ serviceIcon @ data ]
};

makeServiceGridRow // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*makeServiceAuthenticationDisplay*)
makeServiceAuthenticationDisplay // beginDefinition;

makeServiceAuthenticationDisplay[ Dynamic[ dmPrefCache_ ], service_String, icon_ ] :=
    DynamicModule[ { display },
        display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ];
        Dynamic[ display, TrackedSymbols :> { display } ],
        Initialization :> createServiceAuthenticationDisplay[ Dynamic @ dmPrefCache, service, icon, Dynamic[ display ] ],
        SynchronousInitialization -> False
    ];

makeServiceAuthenticationDisplay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*createServiceAuthenticationDisplay*)
createServiceAuthenticationDisplay // beginDefinition;

createServiceAuthenticationDisplay[ Dynamic[ dmPrefCache_ ], service_, icon_, Dynamic[ display_ ] ] := Enclose[
    Module[ { type },
        type = ConfirmBy[
            Quiet[
                credentialType @ service,
                { ServiceConnections`SavedConnections::wname, ServiceConnections`ServiceConnections::wname }
            ],
            StringQ,
            "CredentialType"
        ];
        display = Grid[
            {
                {
                    Spacer[ 5 ],
                    If[ type === "None",
                        Overlay[ { icon, Graphics[ Background -> LightDarkSwitched[ GrayLevel[ 1, 0.5 ], GrayLevel[ 0.098, 0.5 ] ], ImageSize -> { 21, 21 } ] } ],
                        icon ],
                    Style[ service, FontColor -> color @ "Gray0_100", FontOpacity -> If[ type === "None", 0.5, 1 ] ],
                    Pane[ "", ImageSize -> Scaled[ 1. ] ],
                    connectOrDisconnectButton[ Dynamic @ dmPrefCache, service, type, icon, Dynamic @ display ]
                }
            },
            Alignment -> { Left, Baseline },
            Spacings -> { 0, Automatic }
        ];
    ],
    throwInternalFailure
];

createServiceAuthenticationDisplay // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsubsubsection::Closed:: *)
(*connectOrDisconnectButton*)
connectOrDisconnectButton // beginDefinition;

connectOrDisconnectButton[ Dynamic[ dmPrefCache_ ], service_String, "None", icon_, Dynamic[ display_ ] ] :=
    Button[
        tr[ "ConnectButton" ],
        display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ];
        clearConnectionCache[ service, False ];
        Quiet[
            Wolfram`LLMFunctions`APIs`Common`ConnectToService @ service
        ];
        createServiceAuthenticationDisplay[ Dynamic @ dmPrefCache, service, icon, Dynamic @ display ],
        Method -> "Queued"
    ];

connectOrDisconnectButton[ Dynamic[ dmPrefCache_ ], service_String, "SystemCredential"|"Environment"|"ServiceConnect", icon_, Dynamic[ display_ ] ] :=
    Button[
        tr[ "DisconnectButton" ],
        display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ];
        disconnectService[ Dynamic @ dmPrefCache, service ];
        createServiceAuthenticationDisplay[ Dynamic @ dmPrefCache, service, icon, Dynamic @ display ],
        Method -> "Queued"
    ];

connectOrDisconnectButton // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Personas*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*personaSettingsPanel*)
personaSettingsPanel // beginDefinition;

personaSettingsPanel[ Dynamic[ dmPrefCache_ ] ] :=
    DynamicModule[
        { display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] },
        Dynamic @ display,
        Initialization            :> (display = disabledAIOverlay[ CreatePersonaManagerPanel[ ], localAIOnly[ ] ]),
        SynchronousInitialization -> False,
        UnsavedVariables          :> { display }
    ];

personaSettingsPanel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tools*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*toolSettingsPanel*)
toolSettingsPanel // beginDefinition;

(* CreateLLMToolManagerPanel manages scope by itself; no need to pass cached global prefs to it *)
toolSettingsPanel[ Dynamic[ dmPrefCache_ ] ] :=
    DynamicModule[
        { display = ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] },
        Dynamic @ display,
        Initialization            :> (display = disabledAIOverlay[ CreateLLMToolManagerPanel[ "GlobalScopeOnly" -> True ], localAIOnly[ ] ]),
        SynchronousInitialization -> False,
        UnsavedVariables          :> { display }
    ];

toolSettingsPanel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Common*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*subsectionText*)
subsectionText // beginDefinition;
subsectionText[ text_ ] /; $CloudEvaluation := Style[ text, "subsectionText", FontColor -> color @ "Gray20_94", FontSize -> 16, FontWeight -> "DemiBold" ];
subsectionText[ text_ ] := Style[ text, "subsectionText", FontColor -> color @ "Gray20_94" ];
subsectionText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*prefsInputField*)
prefsInputField // beginDefinition;

prefsInputField[ None, update_Function, type_, Hold[ initialValue_ ], opts: OptionsPattern[ ] ] :=
    prefsInputField0[ update, type, Hold @ initialValue, opts ];

prefsInputField[ label_, update_Function, type_, Hold[ initialValue_ ], opts: OptionsPattern[ ] ] := Grid[
    { { label, prefsInputField0[ update, type, Hold @ initialValue, opts ] } },
    Alignment -> { Automatic, Baseline },
    BaseStyle -> { "leadinText", FontColor -> color @ "Gray0_100" },
    Spacings  -> 0.5
];

prefsInputField // endDefinition;


prefsInputField0 // beginDefinition;

(* "InputFieldAppearance:RoundedFrame" TemplateBox definition in Core.nb is not flexible enough, so modify it here *)
prefsInputField0[ Function[ args___ ], type_, Hold[ initialValue_ ], opts: OptionsPattern[ ] ] :=
DynamicModule[ { localValue },
    Framed[
        InputField[ Dynamic[ localValue, Function[ localValue = #; args ] ], type,
            DeleteDuplicatesBy[
                Flatten @ {
                    opts,
                    Alignment        -> { Left, Top },
                    Appearance       -> "Frameless",
                    BaseStyle        -> { "controlText", FontColor -> color @ "Gray0_100" },
                    ContinuousAction -> False,
                    Enabled          -> Automatic,
                    FrameMargins     -> { { 6, 6 }, { 4, 4 } },
                    ImageMargins     -> { { Automatic, Automatic }, { Automatic, Automatic } }
                },
                ToString @* First
            ]
        ],
        Alignment        -> { Left, Center },
        Background       -> color @ "Gray100_10",
        BaseStyle        -> color @ "Gray0_100",
        (* The following FrameBoxOptions do not work well in cloud, so disable if needed: *)
        BaselinePosition -> If[ TrueQ @ $CloudEvaluation, Automatic, Top -> Scaled[ 1.3 ] ],
        FrameMargins     -> 0,
        FrameStyle       -> { AbsoluteThickness[ 1. ], color @ "Gray80_47" },
        RoundingRadius   -> 3
    ],
    Initialization            :> (localValue = initialValue),
    SynchronousInitialization -> False
];

prefsInputField0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*prefsCheckbox*)
prefsCheckbox // beginDefinition;

prefsCheckbox[ Function[ args___ ], label_, Hold[ initialValue_ ], rest___ ] :=
DynamicModule[ { localValue = None },
    Grid[
        { {
            Checkbox[ Dynamic[ localValue, Function[ localValue = #; args ] ], rest ],
            Toggler[
                Dynamic[ localValue, Function[ localValue = #; args ] ],
                { True -> label, False -> label },
                rest,
                BaselinePosition -> Scaled[ 0.2 ],
                BaseStyle        -> { "checkboxText", FontColor -> color @ "Gray0_100" }
            ]
        } },
        Alignment -> { Left, Center },
        Spacings  -> 0.2
    ],
    Initialization :> (localValue = initialValue)
];

prefsCheckbox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*prefsPopupMenu*)
prefsPopupMenu // beginDefinition;

prefsPopupMenu[ Function[ args___ ], choices_, Hold[ initialValue_ ], rest___ ] :=
DynamicModule[ { localValue = None },
    PopupMenu[
        Dynamic[ localValue, Function[ localValue = #; args ] ],
        choices,
        rest ],
    Initialization :> (localValue = initialValue)
];

prefsPopupMenu // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*infoTooltip*)
infoTooltip // beginDefinition;
infoTooltip[ label_, tooltip_ ] := Row @ { label, Spacer[ 3 ], Tooltip[ $infoIcon, tooltip ] };
infoTooltip // endDefinition;

$infoIcon := $infoIcon = chatbookExpression[ "InformationTooltip" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*popupValue*)
popupValue // beginDefinition;

popupValue[ value_String ] :=
    value -> value;

popupValue[ value_String, label: Except[ $$unspecified ] ] :=
    value -> label;

popupValue[ value_String, label: Except[ $$unspecified ], icon: Except[ $$unspecified ] ] :=
    If[ TrueQ @ $noIcons,
        value -> label,
        value -> Row[ { resizeMenuIcon @ icon, label }, Spacer[ 1 ] ]
    ];

popupValue // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*ensureServiceName*)
ensureServiceName // beginDefinition;
ensureServiceName // Attributes = { HoldFirst };

ensureServiceName[ symbol_Symbol, Dynamic[ dmPrefCache_ ] ] :=
    With[ { service = symbol },
        service /; StringQ @ service
    ];

ensureServiceName[ symbol_Symbol, Dynamic[ dmPrefCache_ ] ] :=
    With[ { service = extractServiceName @ Lookup[ dmPrefCache, "Model" ] },
        (symbol = service) /; StringQ @ service
    ];

ensureServiceName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*extractServiceName*)
extractServiceName // beginDefinition;
extractServiceName[ _String ] := "OpenAI";
extractServiceName[ KeyValuePattern[ "Service" -> service_String ] ] := service;
extractServiceName[ _ ] := $DefaultModel[ "Service" ];
extractServiceName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*extractModelName*)
extractModelName // beginDefinition;
extractModelName[ name_String ] := name;
extractModelName[ KeyValuePattern[ "Name" -> name: _String|Automatic ] ] := name;
extractModelName[ _ ] := $DefaultModel[ "Name" ];
extractModelName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*getServiceDefaultModel*)
getServiceDefaultModel // beginDefinition;

getServiceDefaultModel[ Dynamic[ dmPrefCache_ ], "LLMKit"|"Wolfram"|"Wolfram LLM Kit"|"Wolfram AI Services"|"Wolfram AI Access" ] := Automatic;

getServiceDefaultModel[ Dynamic[ dmPrefCache_ ], service_String ] := Enclose[
    Module[ { lastSelected, name },
        (* Get last selected models by service: *)
        lastSelected = Replace[
            Association @ Lookup[ dmPrefCache, "ServiceDefaultModel" ],
            Except[ _? AssociationQ ] :> <| |>
        ];

        (* The last model name that was selected for this service (if it exists): *)
        name = ConfirmMatch[
            Lookup[ lastSelected, service, Inherited ],
            _String|Automatic|Inherited,
            "Name"
        ];

        (* If the service has not been selected before, choose a default model by service name and save it: *)
        If[ ! StringQ @ name,
            name = ConfirmMatch[ chooseDefaultModelName @ service, _String|Automatic, "DefaultName" ];
            If[ name === Automatic,
                (* Never prompt for an API key here; makeModelNameSelector shows a connect button instead: *)
                Replace[
                    Block[ { $allowConnectionDialog = False }, getServiceModelList @ service ],
                    { KeyValuePattern[ "Name" -> s_String ], ___ } :> (name = s)
                ]
            ];
            lastSelected[ service ] = name;
            dmPrefCache[ "ServiceDefaultModel" ] = CurrentChatSettings[ $FrontEnd, "ServiceDefaultModel" ] = lastSelected;
        ];

        (* Return the name: *)
        ConfirmMatch[ name, _String|Automatic, "Result" ]
    ],
    throwInternalFailure
];

getServiceDefaultModel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*ServiceConnection Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*disconnectService*)
disconnectService // beginDefinition;

disconnectService[ Dynamic[ dmPrefCache_ ], service_String ] :=
    With[ { key = credentialKey @ service },
        Unset @ SystemCredential @ key;
        SetEnvironment[ key -> None ];
        clearConnectionCache @ service;
        If[ extractServiceName @ Lookup[ dmPrefCache, "Model" ] === service,
            dmPrefCache[ "Model" ] = CurrentChatSettings[ $FrontEnd, "Model" ] = $DefaultModel;
            (* Rebuild the panel so the service and model selectors show the new default model: *)
            updateDynamics[ "Preferences" ];
            forceRefreshCloudPreferences[ ]
        ];
        updateDynamics[ "Services" ]
    ];

disconnectService // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*credentialType*)
credentialType // beginDefinition;
credentialType[ service_String? systemCredentialQ      ] := "SystemCredential";
credentialType[ service_String? environmentCredentialQ ] := "Environment";
credentialType[ service_String? savedConnectionQ       ] := "ServiceConnect";
credentialType[ service_String? serviceConnectionQ     ] := "ServiceConnect";
credentialType[ service_String ] := "None";
credentialType // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*systemCredentialQ*)
systemCredentialQ // beginDefinition;
systemCredentialQ[ service_String ] := StringQ[ SystemCredential @ credentialKey @ service ];
systemCredentialQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*environmentCredentialQ*)
environmentCredentialQ // beginDefinition;
environmentCredentialQ[ service_String ] := StringQ[ Environment @ credentialKey @ service ];
environmentCredentialQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*credentialKey*)
credentialKey // beginDefinition;
credentialKey[ service_String ] := ToUpperCase @ service <> "_API_KEY";
credentialKey // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*savedConnectionQ*)
savedConnectionQ // beginDefinition;

savedConnectionQ[ service_String ] :=
    MatchQ[ serviceObjects @ service, { __ } ];

savedConnectionQ // endDefinition;

serviceObjects := serviceObjects = Symbol[ "System`ServiceObjects" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*serviceConnectionQ*)
serviceConnectionQ // beginDefinition;

serviceConnectionQ[ service_String ] :=
    savedConnectionQ @ service;

serviceConnectionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*clearConnectionCache*)
clearConnectionCache // beginDefinition;

clearConnectionCache[ service_String ] :=
    clearConnectionCache[ service, True ];

clearConnectionCache[ service_String, delete: True|False ] := (
    Needs[ "Wolfram`LLMFunctions`" -> None ];
    If[ delete,
        DeleteObject @ serviceObjects @ service;
    ];
    InvalidateServiceCache[ ];
);

clearConnectionCache // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*UI Elements*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$loadingPopupMenu*)
$loadingPopupMenu = PopupMenu[ "x", { "x" -> ProgressIndicator[ Appearance -> { "Percolate", color @ "Gray85_39" } ] }, Enabled -> False ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$verticalSpacer*)
$verticalSpacer = { Pane[ "", ImageSize -> { Automatic, 20 } ], SpanFromLeft };

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resetButton*)
resetButton[ Dynamic[ tab_ ], Dynamic[ dmPrefCache_ ] ] :=
    Module[ { icon, label },
        icon = Style[
            Dynamic[ RawBoxes @ FEPrivate`FrontEndResource[ "FEBitmaps", "SyntaxColorResetIcon" ][ # ] ]&[
                LightDarkSwitched[ GrayLevel[ 0.3922 ], GrayLevel[ 0.8329 ] ]
            ],
            GraphicsBoxOptions -> { BaselinePosition -> Scaled[ 0.1 ] }
        ];

        label = Grid[
            { { icon, Dynamic @ FEPrivate`FrontEndResource[ "PreferencesDialog", "ResetAllSettingsText" ] } },
            Alignment -> { Automatic, Baseline },
            BaseStyle -> { FontColor -> color @ "Gray0_100" }
        ];

        Button[
            label,

            Needs[ "Wolfram`Chatbook`" -> None ];
            resetChatPreferences[ Dynamic @ dmPrefCache, Replace[ tab, $$unspecified -> "Services" ] ]
            ,
            BaseStyle -> {
                FontFamily -> Dynamic @ FrontEnd`CurrentValue[ "ControlsFontFamily" ],
                FontSize   -> Dynamic @ FrontEnd`CurrentValue[ "ControlsFontSize" ],
                FontColor  -> color @ "Gray0_100"
            },
            ImageSize -> Automatic,
            Method    -> "Queued"
        ]
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*resetChatPreferences*)
(* These must match the controls shown on the Notebooks tab, plus "Assistance" (see below). The model selector is shared
   with the Services tab, so resetting either tab resets the model; updateDynamics[ "Preferences" ] rebuilds both tabs so
   they show the new value. The cloud preferences cell doesn't track that trigger, so forceRefreshCloudPreferences
   rebuilds it instead. *)
$notebooksTabSettingKeys = {
    (* The "Assistance" checkbox is currently hidden (see makeDefaultSettingsContent), but versions that showed it may
       have stored "Assistance" -> True globally, and this reset is the only way to clear that from the UI: *)
    "Assistance",
    "AutoApplyNotebookEdits",
    "AutoFormat",
    "ChatHistoryLength",
    "IncludeHistory",
    "LLMEvaluator",
    "MergeMessages",
    "Model",
    "Multimodal",
    "NotebookEditing",
    "OpenAIAPICompletionURL",
    "ServiceDefaultModel",
    "Temperature",
    "ToolCallFrequency",
    "ToolsEnabled",
    "UserInstructions"
};

$personasTabSettingKeys = { "PersonaFavorites", "VisiblePersonas" };

resetChatPreferences // beginDefinition;

resetChatPreferences[ Dynamic[ dmPrefCache_ ], "Notebooks" ] := (
    unsetChatSettingsKeys[ $FrontEnd, $notebooksTabSettingKeys ];
    CurrentChatSettings[ $FrontEndSession, "AutoApplyNotebookEdits" ] =.; (* its checkbox shows the session's value *)
    dmPrefCache = CurrentChatSettings[ $FrontEnd ];
    updateDynamics[ "Preferences" ];
    forceRefreshCloudPreferences[ ];
);

resetChatPreferences[ Dynamic[ dmPrefCache_ ], "Personas" ] := (
    (* TODO: choice dialog to uninstall personas *)
    unsetChatSettingsKeys[ $FrontEnd, $personasTabSettingKeys ];
    dmPrefCache = CurrentChatSettings[ $FrontEnd ];
    updateDynamics[ "Personas" ];
);

resetChatPreferences[ Dynamic[ dmPrefCache_ ], "Tools" ] := (
    CurrentChatSettings[ $FrontEnd, "ToolSelectionType" ] = Inherited;
    CurrentChatSettings[ $FrontEnd, "ToolSelections"    ] = Inherited;
    dmPrefCache[ "ToolSelectionType" ] = CurrentChatSettings[ $FrontEnd, "ToolSelectionType" ];
    dmPrefCache[ "ToolSelections"    ] = CurrentChatSettings[ $FrontEnd, "ToolSelections"    ];
    (* TODO: choice dialog to uninstall tools *)
    updateDynamics[ "Tools" ];
);

resetChatPreferences[ Dynamic[ dmPrefCache_ ], "Services" ] := (
    (* TODO: choice dialog to clear service connections *)
    CurrentChatSettings[ $FrontEnd, "Model" ] = Inherited;
    CurrentChatSettings[ $FrontEnd, "ServiceDefaultModel" ] = Inherited;
    dmPrefCache[ "Model" ] = CurrentChatSettings[ $FrontEnd, "Model" ];
    dmPrefCache[ "ServiceDefaultModel" ] = CurrentChatSettings[ $FrontEnd, "ServiceDefaultModel" ];
    Needs[ "LLMServices`" -> None ];
    LLMServices`ResetServices[ ];
    InvalidateServiceCache[ ];
    updateDynamics[ "Preferences" ];
    forceRefreshCloudPreferences[ ];
);

resetChatPreferences // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Navigation*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*openPreferencesPage*)
openPreferencesPage // beginDefinition;

openPreferencesPage[ ] :=
    openPreferencesPage[ "Services" ];

openPreferencesPage[ page: $$preferencesPage ] := (
    CurrentChatSettings[ $FrontEnd, "CurrentPreferencesTab" ] = page;
    NotebookTools`OpenPreferencesDialog @ { "AI", page }
);

openPreferencesPage[ page: $$preferencesPage, id_ ] := (
    CurrentChatSettings[ $FrontEnd, "CurrentPreferencesTab" ] = page;
    NotebookTools`OpenPreferencesDialog[ { "AI", page }, { "AI", page, id } ]
);

openPreferencesPage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*highlightControl*)
highlightControl // beginDefinition;
highlightControl[ expr_, tab_, id_ ] /; $inFrontEndScope := Style[ expr, Background -> highlightColor[ tab, id ] ];
highlightControl[ expr_, tab_, id_ ] := Style @ expr;
highlightControl // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*highlightColor*)
highlightColor // beginDefinition;

highlightColor[ tab_, id_ ] /; $CloudEvaluation := None

highlightColor[ tab_, id_ ] :=
    With[
        {
            hid := FrontEnd`AbsoluteCurrentValue[
                $FrontEndSession,
                { PrivateFrontEndOptions, "DialogSettings", "Preferences", "ControlHighlight", "HighlightID" },
                None
            ],
            color := FrontEnd`AbsoluteCurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "HighlightColor" }, None ]
        },
        Dynamic @ If[ hid === { "AI", tab, id }, color, None ]
    ];

highlightColor // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
