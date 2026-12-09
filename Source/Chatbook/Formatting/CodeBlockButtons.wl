(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`Common`"    ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*codeBlockButtonBoxes*)
(*
    The buttons below code blocks in the display functions of the "ChatCodeBlockTemplate" styles, which are built with
    the stylesheets (Developer/Resources/Styles.wl and WorkspaceStyles.wl). The front end draws them without the main
    kernel, which is busy until the chat finishes: the front end checks the code block's language (#2) itself, and the
    buttons only call the kernel when they're clicked (codeBlockButtonAction). The sidebar's style is made from the
    "Workspace" one, and the ACP window's style uses the "ACP" buttons. Cloud notebooks use floatingButtonGrid instead
    (see codeBlockTemplate).
*)
codeBlockButtonBoxes // beginDefinition;

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::UnscopedObjectError:: *)
codeBlockButtonBoxes[ type: "Chatbook"|"Workspace"|"ACP" ] := ReplaceAll[
    (* A tooltip's TagBox has a function for its annotation, whose slots would also be filled in a display function: *)
    ReplaceAll[
        ToBoxes @ PaneSelector[
            {
                True  -> buttonRow @ codeBlockButtonRow[ type, "Text" ],
                False -> buttonRow @ codeBlockButtonRow[ type, "Code" ]
            },
            feDynamic @ feLanguageQ[ "Text" ],
            ImageSize -> Automatic
        ],
        TagBox[ boxes_, _Function ] :> boxes
    ],
    $codeBlockLanguage -> #2
];

(* Cloud notebooks don't have the front end resources, so their buttons are made in the kernel: *)
codeBlockButtonBoxes[ "Cloud" ] := DynamicBox[ ToBoxes @ Wolfram`Chatbook`Common`floatingButtonGrid[ #1, #2 ] ];
(* :!CodeAnalysis::EndBlock:: *)

codeBlockButtonBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*codeBlockButtonRow*)
codeBlockButtonRow // beginDefinition;

codeBlockButtonRow[ "Chatbook", "Text" ] := {
    feButton[ $insertInputButtonLabel, "Insert" ],
    feButton[ $copyToClipboardButtonLabel, "Copy" ]
};

(* For external languages, the evaluate button is the language's icon. Other languages have no evaluate button: *)
codeBlockButtonRow[ "Chatbook", "Code" ] := {
    PaneSelector[
        {
            "Wolfram"  -> feButton[ $insertEvaluateButtonLabel, "Evaluate" ],
            "External" -> feButton[ iconEvaluateLabel @ $feLanguageIcon, "Evaluate" ]
        },
        feDynamic @ FEPrivate`Switch[ $feLanguage, "Wolfram", "Wolfram", None, None, _, "External" ],
        BaselinePosition -> Baseline,
        ImageSize        -> Automatic
    ],
    feButton[ $insertInputButtonLabel, "Insert" ],
    feButton[ $copyToClipboardButtonLabel, "Copy" ]
};

codeBlockButtonRow[ "Workspace", "Text" ] := {
    feButton[ $copyToClipboardButtonLabelWorkspaceChat, "Copy" ]
};

codeBlockButtonRow[ "Workspace", "Code" ] := {
    feButton[ $copyToClipboardButtonLabelWorkspaceChat, "Copy" ],
    PaneSelector[
        { True -> feButton[ workspaceEvaluateLabel @ $feLanguageIcon, "Evaluate" ] },
        feDynamic @ FEPrivate`If[ FEPrivate`SameQ[ $feLanguage, None ], False, True ],
        BaselinePosition -> Baseline,
        ImageSize        -> Automatic
    ]
};

(* Code written by an external agent (ACP windows) can be copied, and Wolfram Language code can be inserted into the
   user's notebook, but nothing is evaluated with a single click (e.g. shell commands would bypass the agent's
   permissions), see also codeBlockButtonAction: *)
codeBlockButtonRow[ "ACP", "Text" ] := {
    feButton[ $copyToClipboardButtonLabelWorkspaceChat, "Copy" ]
};

codeBlockButtonRow[ "ACP", "Code" ] := {
    feButton[ $copyToClipboardButtonLabelWorkspaceChat, "Copy" ],
    PaneSelector[
        { True -> feButton[ $insertInputButtonLabelWorkspaceChat, "Insert" ] },
        feDynamic @ FEPrivate`SameQ[ $feLanguage, "Wolfram" ],
        BaselinePosition -> Baseline,
        ImageSize        -> Automatic
    ]
};

codeBlockButtonRow // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Front end language tests*)
(*
    These are evaluated by the front end, where $codeBlockLanguage is the code block's language (#2). They match
    language names and aliases case-insensitively, like the kernel (wolframLanguageQ, externalLanguageQ).
*)
feLanguageQ // beginDefinition;
feLanguageQ[ "Text" ] := FEPrivate`MemberQ[ { "text", "plaintext" }, FEPrivate`ToLowerCase @ $codeBlockLanguage ];
feLanguageQ // endDefinition;

(* The code block's language: "Wolfram", one of $externalLanguages, or None for languages that can't be evaluated: *)
$feLanguage := FEPrivate`Switch[
    FEPrivate`ToLowerCase @ $codeBlockLanguage,
    Sequence @@ Flatten @ {
        { ToLowerCase @ #, "Wolfram" } & /@ List @@ First @ $wlCodeString,
        Cases[
            $externalLanguageRules,
            HoldPattern[ StringExpression[ StartOfString, alias_String, EndOfString ] -> lang_String ] :>
                { ToLowerCase @ alias, lang }
        ]
    },
    _,
    None
];

(* The evaluate icon for the language. A front end resource whose name is computed fails in content that's updated
   asynchronously, where it's shown as an unknown FEPrivateFrontEndResource box, so each icon is a fixed resource: *)
$feLanguageIcon := PaneSelector[
    Prepend[
        # -> feIcon[ "ExternalLanguageIcon" <> StringDelete[ #, "-" ] ] & /@ $externalLanguages,
        "Wolfram" -> feIcon[ "WorkspaceCodeBlockInsertAndEvaluate" ]
    ],
    feDynamic @ $feLanguage,
    BaselinePosition -> Baseline,
    ImageSize        -> Automatic
];

feDynamic // Attributes = { HoldFirst };
feDynamic[ expr_ ] := With[ { e = expr }, Dynamic[ e, Evaluator -> None ] ];

feIcon[ name_String ] := Dynamic[ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", name ], Evaluator -> None ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*feButton*)
feButton // beginDefinition;

feButton[ label_, action_String ] := button[
    label,
    Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
    Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "CodeBlockButton", action, EvaluationCell[ ] ]
];

feButton // endDefinition;

buttonRow[ buttons_List ] := Grid[ { buttons }, Alignment -> Top, Spacings -> 0.2 ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*iconEvaluateLabel*)
(* The "Insert and evaluate" button of an external language in chat notebooks: the language's icon and the label that
   the Wolfram Language button has. *)
iconEvaluateLabel[ icon_ ] := With[ { labeled = labeledIcon[ icon, "FormattingInsertContentAndEvaluateLabel" ] },
    fancyTooltip[
        MouseAppearance[
            buttonMouseover[
                buttonFrameDefault @ labeled,
                buttonFrameHover   @ labeled,
                buttonFramePressed @ labeled
            ],
            "LinkHand"
        ],
        tr[ "FormattingInsertContentAndEvaluateTooltip" ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*workspaceEvaluateLabel*)
workspaceEvaluateLabel[ icon_ ] := With[ { labeled = labeledIcon[ icon, "FormattingInsertContentAndEvaluateLabel" ] },
    fancyTooltip[
        MouseAppearance[
            buttonMouseover[
                buttonFrameDefault[ labeled, True ],
                buttonFrameHover[   labeled, True ],
                buttonFramePressed[ labeled, True ]
            ],
            "LinkHand"
        ],
        (* In the assistant window, finding the target notebook can scan all open notebooks (the sidebar uses its own
           notebook), so wait until the tooltip is shown. Only front end values are tracked: the lookup reads Chatbook
           symbols that change on every catchTop call, which would otherwise rescan the notebooks while the tooltip is
           open, e.g. twice a second while a response streams. *)
        Dynamic[
            Quiet @ Needs[ "Wolfram`Chatbook`" -> None ];
            Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "CodeBlockTargetLabel", EvaluationNotebook[ ] ],
            TrackedSymbols :> { }
        ]
    ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*codeBlockButtonAction*)
codeBlockButtonAction // beginDefinition;

codeBlockButtonAction[ "Copy"  , cell_CellObject ] := copyCodeBlock @ cell;
codeBlockButtonAction[ "Insert", cell_CellObject ] := insertCodeBelow[ cell, False ];

(* An external agent's code (ACP windows) is never evaluated with a click (see codeBlockButtonRow[ "ACP", ... ]): an
   evaluate button of a style without the ACP buttons only inserts Wolfram Language code, and does nothing for other
   languages: *)
codeBlockButtonAction[ "Evaluate", cell_CellObject ] /; TrueQ @ acpWindowQ @ cell :=
    If[ MatchQ[ getCodeBlockContent @ cell, Cell[ _, "Input", ___ ] ], insertCodeBelow[ cell, False ] ];

(* The sidebar has the assistant window's buttons, but inserts code in its own notebook: *)
codeBlockButtonAction[ "Evaluate", cell_CellObject ] := insertCodeBelow[
    cell,
    If[ TrueQ @ currentChatContainerSetting[ topParentCell @ cell, "SidebarChat" ], "Sidebar", True ]
];

codeBlockButtonAction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*floatingButtonGrid*)
(* The buttons for cloud notebooks, which are made in the kernel ("ChatCodeBlockTemplateCloud"): *)
floatingButtonGrid // beginDefinition;

floatingButtonGrid[ cell_Cell, lang_ ] :=
    Grid[
        {
            codeBlockButtons[ lang, EvaluationCell[ ], False ]
        },
        Alignment -> Top,
        Spacings  -> 0.2
    ];

(* this is a placeholder during active stream-of-thought *)
floatingButtonGrid[ "Disabled", lang_ ] := buttonFrameDefault @ labeledIcon[ { "WorkspaceCodeBlockCopy", "Disabled" }, "FormattingCopyToClipboardLabel" ]

(* TODO: I'm assuming this still works on the cloud as written *)
(* For cloud notebooks (no attached cell) *)
floatingButtonGrid[ string_, lang_ ] := RawBoxes @ templateBox[
    {
        ToBoxes @ Grid[
            {
                codeBlockButtons[ lang, string, False ]
            },
            Alignment -> Top,
            Spacings  -> 0.2
        ]
    },
    "ChatCodeBlockButtonPanel"
];

floatingButtonGrid // endDefinition;

codeBlockButtons // beginDefinition;

codeBlockButtons[ lang_, target_, workspaceQ_ ] /; plaintextLanguageQ @ lang := {
    button[ $insertInputButtonLabel, insertCodeBelow[ target, False ] ],
    button[ If[ TrueQ @ workspaceQ, $copyToClipboardButtonLabelWorkspaceChat, $copyToClipboardButtonLabel ], copyCodeBlock @ target ]
};

codeBlockButtons[ lang_, target_, workspaceQ_ ] := {
    button[ evaluateLanguageLabel[ lang, workspaceQ ], insertCodeBelow[ target, True ] ],
    button[ $insertInputButtonLabel, insertCodeBelow[ target, False ] ],
    button[ If[ TrueQ @ workspaceQ, $copyToClipboardButtonLabelWorkspaceChat, $copyToClipboardButtonLabel ], copyCodeBlock @ target ]
};

codeBlockButtons // endDefinition;

plaintextLanguageQ // beginDefinition;
plaintextLanguageQ[ language_String ] := MemberQ[ { "text", "plaintext" }, ToLowerCase @ language ];
plaintextLanguageQ[ ___ ] := False;
plaintextLanguageQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*evaluateLanguageLabel*)
evaluateLanguageLabel[ name_String, False ] :=
    With[ { icon = $languageIcons @ name },
        iconEvaluateLabel @ icon /; MatchQ[ icon, _Graphics | _Image | _Dynamic ]
    ];

evaluateLanguageLabel[ ___ ] := $insertEvaluateButtonLabel;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*targetNotebookLabel*)
(* The tooltip of the evaluate button in the assistant window and sidebar, shown when the tooltip is: *)
targetNotebookLabel // beginDefinition;

targetNotebookLabel[ nbo_NotebookObject ] :=
    targetNotebookLabel[ nbo, GetFocusedNotebook @ nbo ];

targetNotebookLabel[ nbo_, None ] :=
    tr[ "FormattingInsertContentAndEvaluateWorkspaceChatTooltipNew" ];

targetNotebookLabel[ nbo_, focused_NotebookObject ] :=
    targetNotebookLabel[ nbo, focused, AbsoluteCurrentValue[ focused, WindowTitle ] ];

targetNotebookLabel[ nbo_, focused_NotebookObject, title_ ] :=
    trTemplate[
        "FormattingInsertContentAndEvaluateWorkspaceChatTooltip",
        Row @ {
            chatbookExpression[ "WorkspaceFocusIndicatorNotebook" ],
            "\[ThinSpace]",
            Style[ formatNotebookTitle @ title, FontWeight -> Bold ]
        }
    ];

targetNotebookLabel // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Buttons*)
(* FIXME: move this stuff to the stylesheet *)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Labels*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$copyToClipboardButtonLabel*)
$copyToClipboardButtonLabel := $copyToClipboardButtonLabel = fancyTooltip[
    MouseAppearance[
        buttonMouseover[
            buttonFrameDefault @ labeledIcon[ "AssistantCopyClipboard", "FormattingCopyToClipboardLabel" ],
            buttonFrameHover   @ labeledIcon[ "AssistantCopyClipboard", "FormattingCopyToClipboardLabel" ],
            buttonFramePressed @ labeledIcon[ "AssistantCopyClipboard", "FormattingCopyToClipboardLabel" ]
        ],
        "LinkHand"
    ],
    tr[ "FormattingCopyToClipboardTooltip" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$copyToClipboardButtonLabelWorkspaceChat*)
$copyToClipboardButtonLabelWorkspaceChat := $copyToClipboardButtonLabelWorkspaceChat = fancyTooltip[
    MouseAppearance[
        buttonMouseover[
            buttonFrameDefault @ labeledIcon[ { "WorkspaceCodeBlockCopy", False }, "FormattingCopyToClipboardLabel" ],
            buttonFrameHover   @ labeledIcon[ { "WorkspaceCodeBlockCopy", False }, "FormattingCopyToClipboardLabel" ],
            buttonFramePressed @ labeledIcon[ { "WorkspaceCodeBlockCopy", False }, "FormattingCopyToClipboardLabel" ]
        ],
        "LinkHand"
    ],
    tr[ "FormattingCopyToClipboardTooltip" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$insertInputButtonLabel*)
$insertInputButtonLabel := $insertInputButtonLabel = fancyTooltip[
    MouseAppearance[
        buttonMouseover[
            buttonFrameDefault @ labeledIcon[ "AssistantCopyBelow", "FormattingInsertContentLabel" ],
            buttonFrameHover   @ labeledIcon[ "AssistantCopyBelow", "FormattingInsertContentLabel" ],
            buttonFramePressed @ labeledIcon[ "AssistantCopyBelow", "FormattingInsertContentLabel" ]
        ],
        "LinkHand"
    ],
    tr[ "FormattingInsertContentTooltip" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$insertInputButtonLabelWorkspaceChat*)
$insertInputButtonLabelWorkspaceChat := $insertInputButtonLabelWorkspaceChat = fancyTooltip[
    MouseAppearance[
        buttonMouseover[
            buttonFrameDefault @ labeledIcon[ "AssistantCopyRight", "FormattingInsertContentLabel" ],
            buttonFrameHover   @ labeledIcon[ "AssistantCopyRight", "FormattingInsertContentLabel" ],
            buttonFramePressed @ labeledIcon[ "AssistantCopyRight", "FormattingInsertContentLabel" ]
        ],
        "LinkHand"
    ],
    tr[ "FormattingInsertContentTooltip" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$insertEvaluateButtonLabel*)
$insertEvaluateButtonLabel := $insertEvaluateButtonLabel = fancyTooltip[
    MouseAppearance[
        buttonMouseover[
            buttonFrameDefault @ labeledIcon[ "AssistantEvaluate", "FormattingInsertContentAndEvaluateLabel" ],
            buttonFrameHover   @ labeledIcon[ "AssistantEvaluate", "FormattingInsertContentAndEvaluateLabel" ],
            buttonFramePressed @ labeledIcon[ "AssistantEvaluate", "FormattingInsertContentAndEvaluateLabel" ]
        ],
        "LinkHand"
    ],
    tr[ "FormattingInsertContentAndEvaluateTooltip" ]
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Actions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertCodeBelow*)
insertCodeBelow // beginDefinition;

insertCodeBelow[ code_ ] := insertCodeBelow[ code, False ];

insertCodeBelow[ cell_CellObject, "Sidebar" ] := insertCodeInUserNotebook[ parentNotebook @ cell, getCodeBlockContent @ cell, "Sidebar" ]

insertCodeBelow[ cell_CellObject, evaluate_ ] :=
    If[ TrueQ @ CurrentChatSettings[ cell, "WorkspaceChat" ] || TrueQ @ CurrentChatSettings[ cell, "SidebarChat" ],
        insertCodeInUserNotebook[ parentNotebook @ cell, getCodeBlockContent @ cell, evaluate ],
        insertCodeBelow[ getCodeBlockContent @ cell, evaluate ]
    ];

insertCodeBelow[ cell_Cell, evaluate_ ] :=
    Module[ { cellObj, nbo },
        cellObj = topParentCell @ EvaluationCell[ ];
        nbo = parentNotebook @ cellObj;
        If[ TrueQ @ CurrentChatSettings[ cellObj, "WorkspaceChat" ] || TrueQ @ CurrentChatSettings[ cellObj, "SidebarChat" ],
            insertCodeInUserNotebook[ nbo, getCodeBlockContent @ cell, evaluate ]
            ,
            insertAfterChatGeneratedCells[ cellObj, getCodeBlockContent @ cell ];
            If[ TrueQ @ evaluate,
                selectionEvaluateCreateCell @ nbo,
                SelectionMove[ nbo, After, CellContents ]
            ]
        ]
    ];

insertCodeBelow[ string_String, evaluate_ ] :=
    insertCodeBelow[ reparseCodeBoxes @ Cell[ BoxData @ string, "Input" ], evaluate ];

insertCodeBelow // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertCodeInUserNotebook*)
insertCodeInUserNotebook // beginDefinition;

insertCodeInUserNotebook[ chatNB_NotebookObject, cell_Cell, "Sidebar" ] := Enclose[
    Module[ { currentSelections, activeSelection, remnantSelection, newCellPosition },

        (* determine the current selections *)
        currentSelections = Replace[ FE`Evaluate @ FEPrivate`GetCurrentSelections @ chatNB, Except[ _Association ] -> <| |> ];
        activeSelection = Lookup[ currentSelections, "ActiveSelection", None ];
        remnantSelection = Lookup[ currentSelections, "RemnantSelection", None ];

        (* pre-write: move the selection as needed *)
        (* If there is a remnant selection in the main content area, then make it the active selection *)
        If[ remnantSelection =!= None,
            With[ { s = remnantSelection }, FE`Evaluate @ FEPrivate`SetCurrentSelections @ <| "ActiveSelection" -> s |> ]
        ];
        (* If there is no selection in the notebook, then move the selection to the bottom *)
        If[ CurrentValue[ chatNB, "SelectionType" ] === None,
            SelectionMove[ chatNB, After, Notebook ]
        ];
        (* If there is at least one cell selected, then move the selection after the last selected cell *)
        With[ { sel = SelectedCells[ chatNB ] },
            If[ MatchQ[ sel, { __ } ],
                SelectionMove[ Last @ sel, After, Cell ]
            ]
        ];

        (* write the cell: utilize "AfterEvaluationGroup" to not break up Input/Output cells *)
        newCellPosition = PreviousCell @ NotebookSelection @ chatNB;
        If[ newCellPosition === None, (* at top of notebook, but may be within the first cell *)
            With[ { cellWithin = First[ SelectedCells[ chatNB ], None ] },
                If[ cellWithin === None,
                    NotebookWrite[ chatNB, cell, All ]
                    ,
                    NotebookWrite[ NotebookLocationSpecifier[ cellWithin, "AfterEvaluationGroup" ], cell, All ]
                ]
            ]
            ,
            NotebookWrite[ NotebookLocationSpecifier[ newCellPosition, "AfterEvaluationGroup" ], cell, All ]
        ];
        With[ { s = remnantSelection }, FE`Evaluate @ FEPrivate`SetCurrentSelections @ <| "RemnantSelection" -> s |> ];
        With[ { s = currentSelections }, FE`Evaluate @ FEPrivate`ReleaseSelectionObjects @ s ];

        selectionEvaluateCreateCell @ chatNB
    ],
    throwInternalFailure
];

insertCodeInUserNotebook[ chatNB_NotebookObject, cell_Cell, evaluate_ ] := Enclose[
    Module[ { nbo, cellObj },
        nbo = ConfirmMatch[ getNotebookForCodeInsertion @ chatNB, _NotebookObject, "UserNotebook" ];
        cellObj = ConfirmMatch[ getLastSelectedCell @ nbo, _CellObject|None, "SelectedCell" ];

        If[ cellObj === None
            ,
            SelectionMove[ nbo, After, Cell, AutoScroll -> True ];
            NotebookWrite[ nbo, preprocessInsertedCell @ cell, All ]
            ,
            insertAfterChatGeneratedCells[ cellObj, cell ]
        ];

        SetSelectedNotebook @ nbo;

        If[ TrueQ @ evaluate,
            selectionEvaluateCreateCell @ nbo,
            SelectionMove[ nbo, After, CellContents ]
        ]
    ],
    throwInternalFailure
];

insertCodeInUserNotebook[ chatNB_NotebookObject, code_String, evaluate_ ] :=
    insertCodeInUserNotebook[ chatNB, reparseCodeBoxes @ Cell[ BoxData @ code, "Input" ], evaluate ];

insertCodeInUserNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*attachCopiedTooltip*)
attachCopiedTooltip // beginDefinition;

attachCopiedTooltip[ ] :=
    AttachCell[
        EvaluationBox[ ],
        Cell[ BoxData[
            PaneBox[
                PanelBox[
                 GridBox[{{PaneBox[
                     DynamicBox[
                      StyleBox[
                       FEPrivate`ImportImage[
                        FrontEnd`FileName[{"Typeset", "ClickToCopy"}, "Checkmark.png"]],
                        Magnification -> 0.5`]],
                     BaselinePosition -> Scaled[0.1`] -> Baseline],
                    DynamicBox[
                     ToBoxes[FEPrivate`FrontEndResource["FEStrings",
                       "clicktocopyDoneTooltip"], StandardForm]]}},
                  GridBoxAlignment -> {"Columns" -> {{Left}}, "Rows" -> {{Baseline}}},
                   GridBoxItemSize -> {"Columns" -> {{Automatic}},
                    "Rows" -> {{Automatic}}},
                  GridBoxSpacings -> {"Columns" -> {{0.3`}}, "Rows" -> {{0}}}],
                 Alignment -> Center,
                 Appearance -> {"Default" ->
                    FrontEnd`FileName[{"Chatbook"}, "CopyTooltip.9.png"]}, ImageSize -> {100, Automatic},
                 FrameMargins -> {{0, 0}, {0, 0}},
                 BaseStyle -> {LineBreakWithin -> Automatic,
                   LinebreakAdjustments -> {1.`, 10, 1, 0, 1}, LineIndent -> 0,
                   Hyphenation -> False,
                   HyphenationOptions -> {"HyphenationCharacter" -> "\[Null]"},
                   FontFamily -> "Source Sans Pro", FontSize -> 12,
                   FontColor -> color @ "Gray50_75"}],
                Alignment    -> { Center, Bottom },
                FrameMargins -> 0,
                ImageSize    -> { All, 60 }
            ]
        ] ],
        { Center, Bottom }, Offset[ { 0, -7 }, Automatic ], { Center, Center },
        RemovalConditions -> { "MouseExit" }
    ];

attachCopiedTooltip // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*copyCodeBlock*)
copyCodeBlock // beginDefinition;
copyCodeBlock[ cell_CellObject ] := copyCodeBlock @ getCodeBlockContent @ cell;
copyCodeBlock[ code_String ] := (CopyToClipboard @ code; attachCopiedTooltip[ ]);
copyCodeBlock[ Cell[ BoxData[ cell_Cell, ___ ] ] ] := copyCodeBlock @ cell;
copyCodeBlock[ Cell[ code_String, ___ ] ] := copyCodeBlock @ code;
copyCodeBlock[ cell_Cell ] := (CopyToClipboard @ cell; attachCopiedTooltip[ ]);
copyCodeBlock // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getNotebookForCodeInsertion*)
getNotebookForCodeInsertion // beginDefinition;
getNotebookForCodeInsertion[ chatNB_NotebookObject ] := getNotebookForCodeInsertion[ chatNB, GetFocusedNotebook @ chatNB ];
getNotebookForCodeInsertion[ _, userNB_NotebookObject ] := userNB;
getNotebookForCodeInsertion[ _, None ] := CreateNotebook[ ];
getNotebookForCodeInsertion // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getLastSelectedCell*)
getLastSelectedCell // beginDefinition;
getLastSelectedCell[ nbo_NotebookObject ] := getLastSelectedCell @ SelectedCells @ nbo;
getLastSelectedCell[ { ___, cell_CellObject } ] := cell;
getLastSelectedCell[ _ ] := None;
getLastSelectedCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*insertAfterChatGeneratedCells*)
insertAfterChatGeneratedCells // beginDefinition;

(* FIXME: outputs do not inherit the "ChatGeneratedCell" tag from inputs in cloud notebooks, so this is a workaround *)
insertAfterChatGeneratedCells[ cellObj_CellObject, cell_Cell ] /; $cloudNotebooks := Enclose[
    Module[ { nbo },
        nbo = ConfirmMatch[ parentNotebook @ cellObj, _NotebookObject, "ParentNotebook" ];
        SelectionMove[ cellObj, After, CellContents ];
        SelectionMove[ nbo, All, Cell ];
        (* If the selection is in the next chat input cell, create cell immediately before so the next chat input
           stays at the bottom *)
        If[ MatchQ[ NotebookRead @ nbo, Cell[ _, "ChatInput", ___ ] ],
            SelectionMove[ nbo, Before, Cell ],
            SelectionMove[ nbo, After, Cell ]
        ];
        NotebookWrite[ nbo, preprocessInsertedCell @ cell, All ];
    ],
    throwInternalFailure
];

insertAfterChatGeneratedCells[ cellObj_CellObject, cell_Cell ] := Enclose[
    Module[ { nbo, allCells, cellsAfter, taggedQ, tagged, generated, skip, skipped, insertionPoint },

        nbo        = ConfirmMatch[ parentNotebook @ cellObj, _NotebookObject, "ParentNotebook" ];
        allCells   = ConfirmMatch[ Cells @ nbo, { __CellObject }, "AllCells" ];
        cellsAfter = Replace[ allCells, { { ___, cellObj, after___ } :> { after }, _ :> { } } ];
        taggedQ    = MemberQ[ Flatten @ List @ #, $chatGeneratedCellTag ] &;

        tagged = ConfirmBy[
            AssociationThread[ cellsAfter -> taggedQ /@ CurrentValue[ cellsAfter, CellTags ] ],
            AssociationQ,
            "Tagged"
        ];

        generated = ConfirmBy[
            AssociationThread[ cellsAfter -> CurrentValue[ cellsAfter, GeneratedCell ] ],
            AssociationQ,
            "Generated"
        ];

        skip = ConfirmBy[
            Merge[ { tagged, generated }, Apply @ Or ],
            AssociationQ,
            "Skip"
        ];

        skipped = ConfirmBy[ TakeWhile[ skip, TrueQ ], AssociationQ, "Inserted" ];
        insertionPoint = ConfirmMatch[ Last[ Keys @ skipped, cellObj ], _CellObject, "InsertionPoint" ];

        SelectionMove[ insertionPoint, After, Cell ];
        NotebookWrite[ nbo, preprocessInsertedCell @ cell, All ];
    ],
    throwInternalFailure
];

insertAfterChatGeneratedCells // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*preprocessInsertedCell*)
preprocessInsertedCell // beginDefinition;
preprocessInsertedCell[ cell_ ] := addInsertedCellTags @ stripMarkdownBoxes @ cell;
preprocessInsertedCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*addInsertedCellTags*)
addInsertedCellTags // beginDefinition;

addInsertedCellTags[ Cell[ a__, CellTags -> tag_String, b___ ] ] :=
    addInsertedCellTags @ Cell[ a, CellTags -> { tag }, b ];

addInsertedCellTags[ Cell[ a__, CellTags -> { tags___String }, b___ ] ] :=
    Cell[ a, CellTags -> DeleteDuplicates @ { $chatGeneratedCellTag, tags }, b ];

addInsertedCellTags[ Cell[ a: Except[ CellTags -> _ ].. ] ] :=
    Cell[ a, CellTags -> { $chatGeneratedCellTag } ];

addInsertedCellTags // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*stripMarkdownBoxes*)
stripMarkdownBoxes // beginDefinition;

stripMarkdownBoxes[ Cell[ BoxData[ TagBox[ TooltipBox[ boxes_, _String ], "MarkdownImage", ___ ], ___ ], a___ ] ] :=
    Cell[ BoxData @ boxes, a ];

stripMarkdownBoxes[ Cell[ BoxData[ TagBox[ boxes_, "MarkdownImage", ___ ], a___ ], ___ ] ] :=
    Cell[ BoxData @ boxes, a ];

stripMarkdownBoxes[ expr: _Cell|_String ] :=
    expr;

stripMarkdownBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*getCodeBlockContent*)
getCodeBlockContent // beginDefinition;
getCodeBlockContent[ cell_CellObject ] := getCodeBlockContent @ NotebookRead @ cell;

getCodeBlockContent[   Cell[    cData_, "ChatCode", cs:"Input", ___ ] ] := reparseCodeBoxes @ Cell[ cData, cs ];
getCodeBlockContent[   Cell[    cData_, cs:"ExternalLanguage", ___, CellEvaluationLanguage -> lang_, ___ ] ] := Cell[ cData, cs, CellEvaluationLanguage -> lang ];
getCodeBlockContent[   Cell[ b_BoxData, "ChatCodeBlock",        ___ ] ] := getCodeBlockContent @ First @ b; (* recurse into BoxData content if a ChatCodeBlock cell *)
getCodeBlockContent[   Cell[   BoxData[ c_Cell ],               ___ ] ] := getCodeBlockContent @ c;         (* recurse into any BoxData inline cells *)
getCodeBlockContent[ c:Cell[    cData_, cs_String,              ___ ] ] := c;                               (* stop recursion at unexpected cell structures *)

(* Skip the shebang line header of scripts: *)
getCodeBlockContent[ Cell[ BoxData[ GridBox[ { _, { c_Cell } }, ___ ], ___ ], ___, TaggingRules -> KeyValuePattern[ "ShebangLine" -> _ ], ___ ] ] :=
    getCodeBlockContent @ c;

getCodeBlockContent[ TemplateBox[ { boxes_, ___ }, "ChatCodeBlockTemplate" | "NotebookAssistant`Sidebar`ChatCodeBlockTemplate", ___ ] ] := getCodeBlockContent @ boxes;
getCodeBlockContent[ DynamicModuleBox[ _, boxes_, ___ ] ] := getCodeBlockContent @ boxes;
getCodeBlockContent[ TagBox[ boxes_, _EventHandlerTag, ___ ] ] := getCodeBlockContent @ boxes;

getCodeBlockContent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reparseCodeBoxes*)
reparseCodeBoxes // beginDefinition;

reparseCodeBoxes[ Cell[ BoxData[ s_String ], a___ ] ] /; $cloudNotebooks :=
    Cell[ BoxData @ usingFrontEnd @ stringToBoxes @ s, a ];

reparseCodeBoxes[ cell_Cell ] :=
    cell;

reparseCodeBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Boxes*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*button*)
button // beginDefinition;
button // Attributes = { HoldRest };

button[ label_, code_, opts___ ] := Button[
    label, code, opts,
    Appearance -> Dynamic @ FEPrivate`FrontEndResource[ "FEExpressions", "SuppressMouseDownNinePatchAppearance" ],
    BaselinePosition -> Baseline
];

button // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buttonMouseover*)
buttonMouseover[ a_, b_ ] := Mouseover[ a, b, BaselinePosition -> Baseline ];
buttonMouseover[ a_, b_, c_ ] := If[ $cloudNotebooks, buttonMouseover[ a, b ], NotebookTools`Mousedown[ a, b, c, BaselinePosition -> Baseline ] ]

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buttonFrameDefault*)
buttonFrameDefault[ expr_, extendMarginsQ: True|False : True ] :=
    Framed[
        expr,
        FrameStyle       -> None,
        Background       -> None,
        BaselinePosition -> Baseline,
        FrameMargins     -> If[ extendMarginsQ, { { 0, 4 }, { 0, 0 } }, 0 ], (* If there's text then we need larger right-margins *)
        RoundingRadius   -> 2
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buttonFrameHover*)
buttonFrameHover[ expr_, extendMarginsQ: True|False : True ] :=
    Framed[
        expr,
        FrameStyle       -> color @ "Blue_B1D5E8_607D8F",
        Background       -> color @ "Gray100_10",
        BaselinePosition -> Baseline,
        FrameMargins     -> If[ extendMarginsQ, { { 0, 4 }, { 0, 0 } }, 0 ], (* If there's text then we need larger right-margins *)
        RoundingRadius   -> 2
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buttonFramePressed*)
buttonFramePressed[ expr_, extendMarginsQ: True|False : True ] :=
    Framed[
        expr,
        FrameStyle       -> color @ "Blue_75C2EB_669CBD",
        Background       -> color @ "Blue_D4F0FF_385061",
        BaselinePosition -> Baseline,
        FrameMargins     -> If[ extendMarginsQ, { { 0, 4 }, { 0, 0 } }, 0 ], (* If there's text then we need larger right-margins *)
        RoundingRadius   -> 2
    ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buttonPane*)
buttonPane[ expr_ ] :=
    Pane[ expr, ImageSize -> { 24, 24 }, ImageSizeAction -> "ShrinkToFit", Alignment -> { Center, Center }, BaselinePosition -> Baseline ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*labeledIcon*)
labeledIcon // beginDefinition;


labeledIcon[ iconTemplateName_String, textResource_String ] :=
    labeledIcon[ { iconTemplateName, False }, textResource ];


labeledIcon[ { iconTemplateName_String, useTemplateBoxQ_ }, textResource_String ] :=
    labeledIcon[
        If[ useTemplateBoxQ,
            RawBoxes @ templateBox[ { }, iconTemplateName ],
            chatbookExpression @ iconTemplateName
        ],
        textResource
    ];

labeledIcon[ { iconTemplateName_String, "Disabled" }, textResource_String ] := Grid[
    {
        {
            buttonPane @ chatbookExpression @ iconTemplateName,
            Style[
                tr @ textResource,
                FontColor  -> LightDarkSwitched[ GrayLevel[ 0.2, 0.5 ], GrayLevel[ 0.9456, 0.5 ] ],
                FontFamily -> "Source Sans Pro",
                FontSize   -> 12
            ]
        }
    },
    Alignment        -> { Left, Baseline },
    BaselinePosition -> { 1, 2 },
    Spacings         -> { 0, 0 }
];

labeledIcon[ icon_, textResource_String ] := Grid[
    {
        {
            buttonPane @ icon,
            Style[
                tr @ textResource,
                FontColor  -> color @ "Gray20_94",
                FontFamily -> "Source Sans Pro",
                FontSize   -> 12
            ]
        }
    },
    Alignment        -> { Left, Baseline },
    BaselinePosition -> { 1, 2 },
    Spacings         -> { 0, 0 }
];


labeledIcon // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*fancyTooltip*)
fancyTooltip[ expr_, tooltip_ ] := Tooltip[
    expr,
    Framed[
        Style[
            tooltip,
            "Text",
            FontColor    -> color @ "Gray54_71",
            FontSize     -> 12,
            FontWeight   -> "Plain",
            FontTracking -> "Plain"
        ],
        Background   -> color @ "Gray98_19",
        FrameStyle   -> color @ "Gray90_36",
        FrameMargins -> 8
    ],
    TooltipDelay -> 0.15,
    TooltipStyle -> { Background -> None, CellFrame -> 0 }
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
