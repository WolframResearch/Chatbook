(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`AgentsWindow`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                  ];
Needs[ "Wolfram`Chatbook`Common`"           ];
Needs[ "Wolfram`Chatbook`ChatModes`Common`" ];
Needs[ "Wolfram`Chatbook`ACP`Common`"       ];

(* The Agents window (see docs/acp-window.md, "The Agents window"): one window per front end session that lists the
   agents of acpAgentIDs[] with their status, sets up the built-in agents (AgentSetup.wl's npm install of the Claude
   and Codex adapters; the download page and "Locate..." of OpenCode and Antigravity), gives a built-in agent a command
   line of the user's own, and registers, edits and removes custom agents (AgentConfig.wl's configuration file). How
   this follows the runtime rules (R1-R8 in docs/acp-window.md, "Threading rules"):
   * Nothing blocks (R1): a setup runs in AgentSetup.wl's state machine; a remote program is chosen with FolderPicker.wl's
     file picker, a local one with the front end's file dialog (FileNameSetter), never with a kernel dialog.
   * The window's state is the kernel store $agentsStore (the open panel, the form's errors and icon, a removal's
     confirmation), changed under PreemptProtect with its change symbol marked dirty (R4, R7). The form's fields are in
     the window's TaggingRules, bound to its input fields in the front end (R8): typing makes no kernel calls.
   * The list is a derived view (R6): a watcher tracks the store's symbol, the agents' symbol (acpAgentsSymbol) and the
     setups' symbol (acpAgentSetupSymbol) and re-renders the list only when its signature changes; a setup's progress
     is a small Dynamic of its own.
   * Agent statuses are file checks that AgentConfig.wl caches (acpAgentStatus); the window refreshes them when it
     opens and with "Check again", never in a Dynamic.
   * Text from the configuration file and the file system (names, paths, hosts) is shown neutralized
     (acpNeutralizeLinearSyntax); action arguments are agent IDs, which the configuration file only accepts in the
     form "Custom-" and 12 hexadecimal digits (or a built-in agent's name). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
$acpAgentsWindowWidth  = 460;   (* points at magnification 0.85; scaled with the owner's magnification *)
$acpAgentsWindowHeight = 560;
$agentsIconSize        = 24;    (* points of an agent's icon in its row *)
$agentsMaxNameLength   = 80;    (* characters of a custom agent's name (as AgentConfig.wl's $maxNameLength) *)
$agentsPathLength      = 54;    (* characters of a path in a status line (the tooltip has all) *)
$agentsLabelWidth      = 84;    (* points of the form's labels *)
$agentsFocusDelay      = Quantity[ 250, "Milliseconds" ]; (* after which a new panel's field gets the cursor *)
$agentsCustomIDPattern = "Custom-" ~~ Repeated[ HexadecimalCharacter, { 12 } ];
$agentsControlCharacter = RegularExpression[ "[\\x00-\\x1f\\x7f]" ];

(* The images that "Choose image..." offers (AgentIcons.wl's acpImportAgentIcon imports these formats) *)
$agentsIconFilters = { "Images" -> { "*.png", "*.jpg", "*.jpeg", "*.gif", "*.bmp", "*.tif", "*.tiff", "*.webp", "*.ico" } };

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Strings*)

(* English defaults for the strings of this file (see acpLabel in Transcript.wl). Every key must also be in the .tr
   files as "ACP" <> key (checked by Tests/ACPWindow.wlt). The setup's own messages are AgentSetup.wl's
   (acpAgentSetupStatusText), the form's argument and environment errors AgentConfig.wl's (acpParseArguments,
   acpParseEnvironment). *)
$acpAgentsWindowStrings = <|
    "AgentsWindowTitle"                 -> "Agents",
    "AgentsWindowSubtitle"              -> "The coding agents you can chat with. Set one up, or register your own.",
    "AgentsWindowCheckAgain"            -> "Check again",
    "AgentsWindowCheckAgainTooltip"     -> "Look for the agents' programs again",
    "AgentsWindowStatusInstalled"       -> "Installed by Chatbook",
    "AgentsWindowStatusNotSetUp"        -> "Not set up",
    "AgentsWindowStatusRemote"          -> "Remote: `host`",
    "AgentsWindowStatusCustomCommand"   -> "Custom command line",
    "AgentsWindowStatusMissing"         -> "Program not found: `path`",
    "AgentsWindowStatusSettingUp"       -> "Setting up\[Ellipsis]",
    "AgentsWindowSetUp"                 -> "Set up\[Ellipsis]",
    "AgentsWindowEdit"                  -> "Edit",
    "AgentsWindowRemove"                -> "Remove",
    "AgentsWindowRemoveConfirm"         -> "Remove `agent`?",
    "AgentsWindowCancel"                -> "Cancel",
    "AgentsWindowClose"                 -> "Close",
    "AgentsWindowRegister"              -> "Register new agent\[Ellipsis]",
    "AgentsWindowSetupIntro"            -> "Chatbook installs the `agent` adapter with npm into its own folder (about `size` MB). Nothing else on your computer is changed.",
    "AgentsWindowSignInHint"            -> "To sign in, run \"`command`\" in a terminal.",
    "AgentsWindowInstall"               -> "Install",
    "AgentsWindowInstallNode"           -> "Install Node.js",
    "AgentsWindowTryAgain"              -> "Try again",
    "AgentsWindowCopyDetails"           -> "Copy details",
    "AgentsWindowOwnCommand"            -> "Use my own command line\[Ellipsis]",
    "AgentsWindowNotFound"              -> "`agent` was not found on this computer. Install it and click Check again, or locate its program.",
    "AgentsWindowGetAgent"              -> "Get `agent`",
    "AgentsWindowLocate"                -> "Locate\[Ellipsis]",
    "AgentsWindowCommandLine"           -> "Command line",
    "AgentsWindowEnvironmentNames"      -> "Environment variables: `names`",
    "AgentsWindowResetDefault"          -> "Reset to default",
    "AgentsWindowUpdate"                -> "Update",
    "AgentsWindowUpdateTooltip"         -> "Install the latest version of the adapter",
    "AgentsWindowFormNewTitle"          -> "Register a new agent",
    "AgentsWindowFormNewHint"           -> "Any program that speaks the Agent Client Protocol (ACP) on its standard input and output.",
    "AgentsWindowFormOwnHint"           -> "Chatbook starts `agent` with this command line instead of the one it finds.",
    "AgentsWindowFormName"              -> "Name",
    "AgentsWindowFormIcon"              -> "Icon",
    "AgentsWindowFormChooseImage"       -> "Choose image\[Ellipsis]",
    "AgentsWindowFormChooseIconTitle"   -> "Choose an icon for the agent",
    "AgentsWindowFormLocation"          -> "Location",
    "AgentsWindowFormLocal"             -> "This computer",
    "AgentsWindowFormRemote"            -> "Another computer (SSH)",
    "AgentsWindowFormHost"              -> "Host",
    "AgentsWindowFormHostHint"          -> "user@host",
    "AgentsWindowFormProgram"           -> "Program",
    "AgentsWindowFormProgramHint"       -> "Path or command name",
    "AgentsWindowFormBrowse"            -> "Browse\[Ellipsis]",
    "AgentsWindowFormChooseProgramTitle"-> "Choose the agent's program",
    "AgentsWindowFormArguments"         -> "Arguments",
    "AgentsWindowFormArgumentsHint"     -> "e.g. acp",
    "AgentsWindowFormEnvironment"       -> "Environment",
    "AgentsWindowFormEnvironmentHint"   -> "NAME=value, one per line",
    "AgentsWindowFormSave"              -> "Save",
    "AgentsWindowErrorNameRequired"     -> "Enter a name.",
    "AgentsWindowErrorNameTooLong"      -> "The name can have at most `n` characters.",
    "AgentsWindowErrorNameInvalid"      -> "The name must be one line of text.",
    "AgentsWindowErrorProgramRequired"  -> "Enter the agent's program.",
    "AgentsWindowErrorProgramNotFound"  -> "No program \"`program`\" was found on this computer.",
    "AgentsWindowErrorRemoteProgram"    -> "Enter a path (/\[Ellipsis] or ~/\[Ellipsis]) or a command name; it can't start with -.",
    "AgentsWindowErrorHostRequired"     -> "Enter the computer as user@host.",
    "AgentsWindowErrorHostInvalid"      -> "This is not a host that ssh can connect to (user@host).",
    "AgentsWindowErrorEnvironmentWindows" -> "Windows can't pass `names` to the program: a value can't contain \"=\" or start or end with a space.",
    "AgentsWindowErrorNotAnImage"       -> "This file is not an image.",
    "AgentsWindowErrorNotSaved"         -> "The agents file could not be written: `file`",
    "AgentsWindowErrorProgramArguments" -> "Enter only the program here, and its arguments in the Arguments field.",
    "AgentsWindowErrorVendorProgram"    -> "`program` is `agent`'s own program, which doesn't speak ACP. Use its ACP adapter, `adapter`."
|>;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Store*)

(* The window's state (one Agents window per front end session):
     "Notebook"      -> the window; Automatic while it opens; None while there is none (also after a kernel restart until
                        the open window is recovered)
     "Panel"         -> None | <| "Agent" -> id ("New": a new custom agent), "Mode" -> "Setup" | "Edit" | "Form" |>: the
                        panel that is open under an agent's row (one at a time)
     "Focus"         -> the highlighted agent (acpShowAgentsWindow's focus, the agent acted on last), or None
     "Errors"        -> <| field -> message |>: the form's errors ("Name", "Icon", "Host", "Program", "Arguments",
                        "Environment", "Save")
     "FormIcon"      -> the form's icon: <| "PNG" -> base64 |> (AgentIcons.wl's acpImportAgentIcon) or None
     "ConfirmRemove" -> the custom agent whose card asks "Remove <name>?", or None
     "Notice"        -> None | String: the error of the last removal
     "OwnerSSH"      -> the SSH settings of the remote ACP window that the window was last shown from (a new agent's form
                        starts on its host, see agentsInitialFields), or None (a local window, or none) *)
$agentsDefaults = <|
    "Notebook"      -> None,
    "Panel"         -> None,
    "Focus"         -> None,
    "Errors"        -> <| |>,
    "FormIcon"      -> None,
    "ConfirmRemove" -> None,
    "Notice"        -> None,
    "OwnerSSH"      -> None
|>;

If[ ! AssociationQ @ $agentsStore, $agentsStore = $agentsDefaults ];
If[ ! ListQ @ $agentsSignature, $agentsSignature = None ];
If[ ! BooleanQ @ $agentsRecoverScheduled, $agentsRecoverScheduled = False ];
(* The window that was just closed: while the front end closes it, it is still in Notebooks[], and the watcher (whose
   symbols the close dropped) would schedule its recovery *)
If[ ! MatchQ[ $agentsClosedWindow, _NotebookObject ], $agentsClosedWindow = None ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsUpdate*)
agentsUpdate // beginDefinition;

agentsUpdate[ changes_Association ] := (
    PreemptProtect[ $agentsStore = <| $agentsStore, changes |> ];
    acpMarkDirty[ "ACPAgentsWindow", { "Store" } ];
    Null
);

agentsUpdate // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Change Symbols*)

(* The store's symbol (the watcher tracks it) and the list view's symbol (bumped by the watcher). Like the setups'
   symbol they are entity symbols of a "turn" that is not a turn ("ACPAgentsWindow"), dropped when the window closes.
   They are created before the window is put in the front end (State.wl: a symbol first made while the front end
   evaluates a Dynamic is not tracked). *)
agentsStoreSymbol // beginDefinition;
agentsStoreSymbol[ ] := acpEntitySymbol[ "ACPAgentsWindow", "Store" ];
agentsStoreSymbol // endDefinition;

agentsViewSymbol // beginDefinition;
agentsViewSymbol[ ] := acpEntitySymbol[ "ACPAgentsWindow", "View" ];
agentsViewSymbol // endDefinition;

agentsEnsureSymbols // beginDefinition;
agentsEnsureSymbols[ ] := (agentsStoreSymbol[ ]; agentsViewSymbol[ ]; acpAgentsSymbol[ ]; acpAgentSetupSymbol[ ]; Null);
agentsEnsureSymbols // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*acpShowAgentsWindow*)

(* Opens the Agents window, or raises the open one (one per front end session; after a kernel restart the open window
   is recovered first), with the agents' statuses checked again. owner: the ACP window it is opened from (the window is
   centered over it and uses its kernel and magnification), or None. focus: an agent ID to highlight (an agent that is
   not set up gets its setup panel), or None. Gives the window (None without a front end; the store is still updated). *)
acpShowAgentsWindow // beginDefinition;

acpShowAgentsWindow[ owner: _NotebookObject | None, focus: _String | None ] := Module[ { existing, nb },
    acpRefreshAgentStatus[ ];
    existing = agentsWindowOf[ ];
    If[ MatchQ[ existing, _NotebookObject ], agentsRecoverWindow @ existing ];
    nb = If[ MatchQ[ existing, _NotebookObject ],
        agentsRaise @ existing;
        existing,
        agentsOpenWindow @ owner
    ];
    (* after a recovery, which resets the store *)
    agentsUpdate @ <| "OwnerSSH" -> agentsOwnerSSH @ owner |>;
    agentsSetFocus @ focus; (* after the window opened: a custom agent's panel sets the form's fields in it *)
    acpMarkDirty[ "ACPAgentsWindow", { "Store" } ]; (* the statuses were cleared *)
    acpPublish[ ];
    If[ StringQ @ focus && MatchQ[ nb, _NotebookObject ], agentsScheduleFocus[ nb, focus ] ];
    nb
];

acpShowAgentsWindow // endDefinition;


(* The SSH settings of a remote ACP window (its record's; a kernel lookup), else None: also for invalid stored settings,
   which name no host for the form *)
agentsOwnerSSH // beginDefinition;
agentsOwnerSSH[ owner_NotebookObject ] := Replace[ acpWindowSSH @ owner, Except[ _Association ] -> None ];
agentsOwnerSSH[ None ] := None;
agentsOwnerSSH // endDefinition;


(* The focus: highlighted, and an agent that is not set up shows its setup panel (unless its card shows a panel). A
   custom agent's setup panel shows its form once its program is found (agentsPanelView): the form's fields are set. *)
agentsSetFocus // beginDefinition;

agentsSetFocus[ None ] := Null;

agentsSetFocus[ id_String ] := Which[
    ! MemberQ[ acpAgentIDs[ ], id ],
        Null,
    acpAgentStatus[ id ][ "State" ] === "NotSetUp" && ! agentsPanelAgentQ[ $agentsStore, id ],
        If[ agentsCustomQ @ id,
            agentsSetForm[ id, "Setup" ],
            agentsUpdate @ <| "Focus" -> id, "Panel" -> <| "Agent" -> id, "Mode" -> "Setup" |>, "Errors" -> <| |>, "ConfirmRemove" -> None |>
        ],
    True,
        agentsUpdate @ <| "Focus" -> id |>
];

agentsSetFocus // endDefinition;


agentsPanelAgentQ // beginDefinition;
agentsPanelAgentQ[ store_Association, id_String ] := MatchQ[ store[ "Panel" ], KeyValuePattern[ "Agent" -> id ] ];
agentsPanelAgentQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Window*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsWindowOf*)

(* The open Agents window (the store's, if it is still one; else found by its TaggingRules), or None *)
agentsWindowOf // beginDefinition;

agentsWindowOf[ ] := If[ $FrontEnd === Null,
    None,
    Replace[
        $agentsStore[ "Notebook" ],
        {
            nb_NotebookObject /; nb =!= $agentsClosedWindow && agentsWindowQ @ nb :> nb,
            _ :> SelectFirst[ Replace[ Notebooks[ ], Except[ _List ] -> { } ], # =!= $agentsClosedWindow && agentsWindowQ @ # &, None ]
        }
    ]
];

agentsWindowOf // endDefinition;


agentsWindowQ // beginDefinition;
agentsWindowQ[ nb_NotebookObject ] := TrueQ @ Quiet @ CurrentValue[ nb, { TaggingRules, "ACPAgents", "Window" } ];
agentsWindowQ[ _ ] := False;
agentsWindowQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsOpenWindow*)
agentsOpenWindow // beginDefinition;

agentsOpenWindow[ owner_ ] := If[ $FrontEnd === Null,
    None,
    Module[ { nb },
        agentsEnsureSymbols[ ];
        (* Automatic: the first rendering of the view must not take the window for one of an earlier kernel *)
        agentsUpdate @ <| "Notebook" -> Automatic |>;
        (* Centered over the ACP window it is opened from, like the file picker, and as large as its magnification
           makes it *)
        nb = contextBlock @ NotebookPut @ acpAgentsNotebook[
            owner,
            acpFolderPickerGeometry[ owner, { $acpAgentsWindowWidth, $acpAgentsWindowHeight } ]
        ];
        If[ MatchQ[ nb, _NotebookObject ],
            agentsUpdate @ <| "Notebook" -> nb |>;
            agentsRaise @ nb,
            agentsUpdate @ <| "Notebook" -> None |>
        ];
        nb
    ]
];

agentsOpenWindow // endDefinition;


agentsRaise // beginDefinition;

agentsRaise[ nb_NotebookObject ] := (
    sessionsMoveToActiveDesktop @ nb;
    Quiet @ SetSelectedNotebook @ nb;
    Null
);

agentsRaise // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentsNotebook*)

(* The window (pure): the header as a docked cell and the list cell; the options of the Sessions window (a deployed
   window that is never saved, excluded from the Notebook Assistant's notebook context), with the owner's kernel, and
   its own marker and the form's fields in its TaggingRules ({"ACPAgents", "Window"}, {"ACPAgents", "Form", field}).
   The list cell is selectable: its input fields take typing. *)
acpAgentsNotebook // beginDefinition;

acpAgentsNotebook[ owner_, geometry_Association ] := Notebook[
    { agentsListCell[ ] },
    Sequence @@ {
        If[ MatchQ[ geometry[ "WindowMargins" ], { { _, _ }, { _, _ } } ], WindowMargins -> geometry[ "WindowMargins" ], Nothing ],
        WindowSize              -> Replace[ geometry[ "WindowSize" ], Except[ { _, _ } ] -> { $acpAgentsWindowWidth, $acpAgentsWindowHeight } ],
        Magnification           -> Replace[ geometry[ "Magnification" ], Except[ _? NumberQ ] -> 0.85 ],
        WindowTitle             -> acpLabel[ "AgentsWindowTitle" ],
        Evaluator               -> If[ MatchQ[ owner, _NotebookObject ], sessionsEvaluator @ owner, "Local" ],
        (* The default (Automatic) adds about 7/8 of the window's height of empty space below the last card *)
        ScrollingOptions        -> { "VerticalScrollRange" -> Fit },
        TaggingRules            -> <|
            "ACPAgents"            -> <| "Window" -> True, "Form" -> <| |> |>,
            "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |>
        |>,
        Background              -> $agentsBackground,
        DockedCells             -> { agentsHeaderCell[ ] },
        CellInsertionPointCell  -> None,
        CellInsertionPointColor -> $agentsBackground,
        ClosingAutoSave         -> False,
        "ClosingSaveDialog"     -> False,
        Deployed                -> True,
        Editable                -> False,
        NotebookEventActions    -> agentsEventActions[ ],
        Saveable                -> False,
        Selectable              -> False,
        ShowCellBracket         -> False,
        StyleDefinitions        -> "Default.nb",
        WindowElements          -> { "VerticalScrollBar" },
        WindowFrameElements     -> { "CloseBox", "ResizeArea" },
        WindowToolbars          -> { }
    }
];

acpAgentsNotebook // endDefinition;


(* Closing the window resets the store; Escape closes the open panel, or the window *)
agentsEventActions // beginDefinition;

agentsEventActions[ ] := Replace[
    { acpActionCode[ "AgentsWindow", "Closed" ], acpActionCode[ "AgentsWindow", "Escape" ] },
    { Hold[ closed_ ], Hold[ escape_ ] } :> { ParentList, "WindowClose" :> closed, "EscapeKeyDown" :> escape }
];

agentsEventActions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsHeaderCell*)

(* The title, what the window is for, and "Check again" (static: nothing in it changes) *)
agentsHeaderCell // beginDefinition;

agentsHeaderCell[ ] := Cell[
    BoxData @ agentsBoxes @ Column[
        {
            Grid[
                { {
                    Style[ acpLabel[ "AgentsWindowTitle" ], FontSize -> 15, FontWeight -> "DemiBold", FontColor -> $sessionsFont ],
                    Item[ "", ItemSize -> Fit ],
                    acpActionButton[
                        blueHueButtonAppearance[
                            Tooltip[
                                Row @ {
                                    $sessionsRefreshIcon,
                                    Spacer[ 5 ],
                                    Style[ acpLabel[ "AgentsWindowCheckAgain" ], FontSize -> 12, FontColor -> $sessionsAccent ]
                                },
                                acpLabel[ "AgentsWindowCheckAgainTooltip" ]
                            ],
                            { Automatic, 24 },
                            { { 6, 6 }, { 0, 0 } }
                        ],
                        { "AgentsWindow", "Refresh" },
                        BoxID -> "ACPAgentsCheckAgain"
                    ]
                } },
                Alignment -> { Left, Center },
                Spacings  -> { 0.5, 0 }
            ],
            Style[ acpLabel[ "AgentsWindowSubtitle" ], FontSize -> 12, FontColor -> $sessionsMuted ]
        },
        Alignment -> Left,
        Spacings  -> 0.1
    ],
    Background           -> $sessionsHeader,
    CellFrame            -> { { 0, 0 }, { 1, 0 } },
    CellFrameColor       -> $sessionsDivider,
    CellFrameMargins     -> { { 16, 10 }, { 9, 10 } },
    CellMargins          -> 0,
    CellTags             -> "ACPAgentsHeader",
    FontColor            -> $sessionsFont,
    FontFamily           -> "Source Sans Pro",
    FontSize             -> 13,
    LineBreakWithin      -> Automatic,
    LineIndent           -> 0,
    PrivateFontOptions   -> { "OperatorSubstitution" -> False },
    Selectable           -> False,
    ShowAutoStyles       -> False,
    ShowCellBracket      -> False,
    ShowStringCharacters -> False
];

agentsHeaderCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsListCell*)

(* The agents (a derived view, see agentsDynamic) *)
agentsListCell // beginDefinition;

agentsListCell[ ] := Cell[
    BoxData @ agentsBoxes @ agentsDynamic[ ],
    Background           -> $agentsBackground,
    CellFrame            -> 0,
    CellFrameMargins     -> 0,
    CellMargins          -> 0,
    CellTags             -> "ACPAgentsList",
    Deployed             -> True,
    Editable             -> False,
    FontColor            -> $sessionsFont,
    FontFamily           -> "Source Sans Pro",
    FontSize             -> 13,
    LineBreakWithin      -> Automatic,
    LineIndent           -> 0,
    LineSpacing          -> { 1, 0 },
    PrivateFontOptions   -> { "OperatorSubstitution" -> False },
    Selectable           -> True,
    ShowAutoStyles       -> False,
    ShowCellBracket      -> False,
    ShowStringCharacters -> False
];

agentsListCell // endDefinition;


(* The derived view (as Sessions.wl's sessionsDynamic): an invisible watcher tracks the store's, the agents' and the
   setups' symbols and bumps the view's symbol when agentsViewSignature changes; the view tracks only that symbol. Both
   load Chatbook first: after a kernel restart the window is still open and its Dynamics are evaluated by a kernel that
   may not have loaded Chatbook yet; the watcher then schedules the window's recovery (agentsSyncView). *)
agentsDynamic // beginDefinition;

agentsDynamic[ ] := agentsDynamic[ agentsStoreSymbol[ ], acpAgentsSymbol[ ], acpAgentSetupSymbol[ ], agentsViewSymbol[ ] ];

agentsDynamic[ HoldComplete[ s_Symbol ], HoldComplete[ a_Symbol ], HoldComplete[ u_Symbol ], HoldComplete[ d_Symbol ] ] := Row @ {
    Dynamic[
        s; a; u;
        Needs[ "Wolfram`Chatbook`" -> None ];
        agentsSyncView @ HoldComplete @ d;
        Spacer[ { 0, 0 } ],
        TrackedSymbols :> { s, a, u }
    ],
    Dynamic[
        d;
        Needs[ "Wolfram`Chatbook`" -> None ];
        agentsRenderView[ ],
        TrackedSymbols :> { d }
    ]
};

agentsDynamic // endDefinition;


(* The watcher's work: the view's symbol is bumped when the signature changed. A store without a window while the
   window shows its view means the kernel was restarted: the window is recovered (once, in the pump). *)
agentsSyncView // beginDefinition;

agentsSyncView[ HoldComplete[ d_Symbol ] ] := acpIsolated @ With[ { sig = agentsViewSignature[ ] },
    If[ $agentsStore[ "Notebook" ] === None, agentsScheduleRecover[ ] ];
    If[ sig =!= $agentsSignature,
        $agentsSignature = sig;
        d = If[ IntegerQ @ d, d + 1, 1 ]
    ];
    Null
];

agentsSyncView // endDefinition;


(* What the list shows: the window's state, and per agent its name, status, configuration and setup state (not the
   setup's progress, which has its own Dynamic; not the owner's host, which only a new form's fields start with: showing
   the window from another ACP window doesn't re-render the list) *)
agentsViewSignature // beginDefinition;

agentsViewSignature[ ] := With[ { ids = acpAgentIDs[ ] },
    {
        KeyDrop[ $agentsStore, { "Notebook", "OwnerSSH" } ],
        {
            #,
            acpAgentDisplayName @ #,
            acpAgentStatus @ #,
            Hash @ acpAgentConfigEntry @ #,
            Lookup[ acpAgentSetupState @ #, { "State", "Phase", "Error" }, None ]
        } & /@ ids
    }
];

agentsViewSignature // endDefinition;


agentsRenderView // beginDefinition;

agentsRenderView[ ] := Replace[
    acpIsolated @ agentsContent[ ],
    _Failure | $Failed | _Missing | Null :> Spacer[ { 0, 0 } ]
];

agentsRenderView // endDefinition;


(* Boxes with full context names (see Sessions.wl's sessionsBoxes) *)
agentsBoxes // beginDefinition;
agentsBoxes[ expr_ ] := Block[ { $Context = "Global`", $ContextPath = { "System`", "Global`" } }, ToBoxes @ expr ];
agentsBoxes // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Focus*)

(* After the view showed a new panel or focus: the form's first field gets the cursor, or the focused agent's card is
   scrolled into view (front end calls in the pump; nothing happens if they fail) *)
agentsScheduleFocus // beginDefinition;

agentsScheduleFocus[ nb_NotebookObject, id_String ] := acpSchedule[ agentsFocus[ nb, id ], $agentsFocusDelay ];

agentsScheduleFocus // endDefinition;


agentsFocus // beginDefinition;

agentsFocus[ nb_NotebookObject, id_String ] := Quiet @ If[ agentsPanelModeQ[ $agentsStore, id, "Form" ],
    FrontEnd`MoveCursorToInputField[ nb, If[ agentsCustomQ @ id || id === "New", "ACPAgentsFormName", "ACPAgentsFormProgram" ] ],
    FrontEndExecute @ FrontEnd`BoxReferenceFind[
        FE`BoxReference[ nb, { { "ACPAgentsCard-" <> id } }, FE`SearchStart -> "StartFromBeginning" ],
        AutoScroll -> True
    ]
];

agentsFocus // endDefinition;


agentsPanelModeQ // beginDefinition;
agentsPanelModeQ[ store_Association, id_String, mode_String ] := MatchQ[ store[ "Panel" ], KeyValuePattern @ { "Agent" -> id, "Mode" -> mode } ];
agentsPanelModeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Kernel Restarts*)

(* After a kernel restart the window is still open, but its views track symbols of the old kernel and the store is
   empty: the list cell is replaced (a fresh view), the window's file picker recovered (FolderPicker.wl), the statuses
   checked again. An open panel is not restored (the form's fields are still in the window's TaggingRules). Scheduled
   by the watcher (agentsSyncView), and done by an action that finds the store without a window. *)
agentsScheduleRecover // beginDefinition;

agentsScheduleRecover[ ] := If[ ! TrueQ @ $agentsRecoverScheduled,
    $agentsRecoverScheduled = True;
    acpSchedule @ agentsRecover[ ]
];

agentsScheduleRecover // endDefinition;


agentsRecover // beginDefinition;

agentsRecover[ ] := (
    $agentsRecoverScheduled = False;
    If[ $agentsStore[ "Notebook" ] === None,
        Replace[ agentsWindowOf[ ], nb_NotebookObject :> agentsRecoverWindow @ nb ]
    ]
);

agentsRecover // endDefinition;


(* Recovers the window if the store does not know it (else nothing) *)
agentsRecoverWindow // beginDefinition;

agentsRecoverWindow[ nb_NotebookObject ] := If[ ! MatchQ[ $agentsStore[ "Notebook" ], nb | Automatic ],
    acpRefreshAgentStatus[ ];
    agentsEnsureSymbols[ ];
    agentsUpdate @ <| $agentsDefaults, "Notebook" -> nb |>;
    $agentsSignature = None;
    agentsReplaceListCell @ nb;
    acpFolderPickerRecover @ nb;
    acpPublish[ ];
    "Recovered"
];

agentsRecoverWindow // endDefinition;


(* An action of a window that the store does not know (a click before the scheduled recovery ran) *)
agentsCheckWindow // beginDefinition;

agentsCheckWindow[ ] := If[ $agentsStore[ "Notebook" ] === None,
    Replace[ agentsWindowOf[ ], nb_NotebookObject :> agentsRecoverWindow @ nb ]
];

agentsCheckWindow // endDefinition;


agentsReplaceListCell // beginDefinition;

agentsReplaceListCell[ nb_NotebookObject ] := Module[ { old },
    old = Replace[ Quiet @ Cells[ nb, CellTags -> "ACPAgentsList" ], Except[ _List ] -> { } ];
    If[ MatchQ[ old, { __CellObject } ],
        contextBlock @ NotebookWrite[ First @ old, agentsListCell[ ], None, AutoScroll -> False ];
        If[ Length @ old > 1, NotebookDelete @ Rest @ old ]
    ];
    Null
];

agentsReplaceListCell // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Actions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentsWindowAction*)

(* ChatbookAction["ACP", "AgentsWindow", name, args...] (UI.wl's acpAction, which isolates it): the window's buttons,
   keys and file choosers. Agents are named by their IDs. Gives the action's result. *)
acpAgentsWindowAction // beginDefinition;

acpAgentsWindowAction[ "Closed" ] := agentsClosed[ ];

acpAgentsWindowAction[ name_String, args___ ] := With[ { result = (agentsCheckWindow[ ]; agentsAction[ name, args ]) },
    acpPublish[ ];
    result
];

acpAgentsWindowAction[ args___ ] := Missing[ "UnknownAction", { args } ];

acpAgentsWindowAction // endDefinition;


agentsAction // beginDefinition;

agentsAction[ "Refresh"       ] := (acpRefreshAgentStatus[ ]; agentsUpdate @ <| "Notice" -> None |>; "Refreshed");
agentsAction[ "SetUp"         , id_String ] := agentsOpenPanel[ id, "Setup" ];
agentsAction[ "Edit"          , id_String ] := If[ agentsCustomQ @ id, agentsOpenForm @ id, agentsOpenPanel[ id, "Edit" ] ];
agentsAction[ "OwnCommand"    , id_String ] := agentsOpenForm @ id;
agentsAction[ "Register"      ] := agentsOpenForm[ "New" ];
agentsAction[ "ClosePanel"    ] := agentsClosePanel[ ];
agentsAction[ "Install"       , id_String ] := agentsStartSetup @ id;
agentsAction[ "InstallNode"   , id_String ] := acpConfirmNodeInstall @ id;
agentsAction[ "CancelSetup"   , id_String ] := acpCancelAgentSetup @ id;
agentsAction[ "CopyDetails"   , id_String ] := agentsCopyDetails @ id;
agentsAction[ "GetAgent"      , id_String ] := agentsGetAgent @ id;
agentsAction[ "ResetCommand"  , id_String ] := agentsResetCommand @ id;
agentsAction[ "Remove"        , id_String ] := agentsUpdate @ <| "ConfirmRemove" -> id, "Focus" -> id, "Notice" -> None |>;
agentsAction[ "CancelRemove"  ] := agentsUpdate @ <| "ConfirmRemove" -> None |>;
agentsAction[ "ConfirmRemove" , id_String ] := agentsRemove @ id;
agentsAction[ "Save"          , nb_ ] := agentsSave[ agentsPanelTarget @ $agentsStore, agentsFormFields @ nb ];
agentsAction[ "ChooseIcon"    , file_String ] := agentsChooseIcon @ file;
agentsAction[ "RemoveIcon"    ] := agentsUpdate @ <| "FormIcon" -> None, "Errors" -> KeyDrop[ $agentsStore[ "Errors" ], "Icon" ] |>;
agentsAction[ "BrowseRemote"  , nb_ ] := agentsBrowseRemote[ nb, agentsFormFields @ nb ];
agentsAction[ "Escape"        ] := agentsEscape[ ];
agentsAction[ name_, args___  ] := Missing[ "UnknownAction", { name, args } ];

agentsAction // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Panels*)
agentsOpenPanel // beginDefinition;

agentsOpenPanel[ id_String, mode_String ] := agentsUpdate @ <|
    "Panel"         -> <| "Agent" -> id, "Mode" -> mode |>,
    "Focus"         -> id,
    "Errors"        -> <| |>,
    "FormIcon"      -> None,
    "ConfirmRemove" -> None,
    "Notice"        -> None
|>;

agentsOpenPanel // endDefinition;


agentsClosePanel // beginDefinition;
agentsClosePanel[ ] := agentsUpdate @ <| "Panel" -> None, "Errors" -> <| |>, "FormIcon" -> None, "ConfirmRemove" -> None |>;
agentsClosePanel // endDefinition;


(* The agent of the open form ("New" for a new custom agent; a custom agent's other panels show its form, see
   agentsPanelView), or None *)
agentsPanelTarget // beginDefinition;

agentsPanelTarget[ store_Association ] := Replace[
    store[ "Panel" ],
    {
        KeyValuePattern @ { "Agent" -> id_String, "Mode" -> "Form" } :> id,
        KeyValuePattern @ { "Agent" -> id_String? agentsCustomQ } :> id,
        _ -> None
    }
];

agentsPanelTarget // endDefinition;


(* Escape: a removal's confirmation is cancelled, else the open panel is closed, else the window *)
agentsEscape // beginDefinition;

agentsEscape[ ] := Which[
    StringQ @ $agentsStore[ "ConfirmRemove" ],
        agentsUpdate @ <| "ConfirmRemove" -> None |>; "CancelledRemove",
    AssociationQ @ $agentsStore[ "Panel" ],
        agentsClosePanel[ ]; "ClosedPanel",
    True,
        Replace[ agentsWindowOf[ ], nb_NotebookObject :> Quiet @ NotebookClose @ nb ];
        agentsClosed[ ];
        "ClosedWindow"
];

agentsEscape // endDefinition;


(* The window is gone (its close box, or Escape): its file picker is closed, the store reset and its symbols dropped *)
agentsClosed // beginDefinition;

agentsClosed[ ] := With[ { nb = $agentsStore[ "Notebook" ] },
    If[ MatchQ[ nb, _NotebookObject ], $agentsClosedWindow = nb; acpFolderPickerCloseWindow @ nb ];
    PreemptProtect[ $agentsStore = $agentsDefaults; $agentsSignature = None ];
    acpTurnDrop[ "ACPAgentsWindow" ];
    "Closed"
];

agentsClosed // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Setup*)
agentsStartSetup // beginDefinition;

agentsStartSetup[ id_String ] := (
    agentsUpdate @ <| "Panel" -> <| "Agent" -> id, "Mode" -> "Setup" |>, "Focus" -> id, "Notice" -> None |>;
    acpStartAgentSetup @ id
);

agentsStartSetup // endDefinition;


(* "Copy details": the end of the failed step's output, else the error message *)
agentsCopyDetails // beginDefinition;

agentsCopyDetails[ id_String ] := With[
    {
        text = Replace[
            Lookup[ acpAgentSetupState @ id, "Detail", None ],
            Except[ _String ] :> Replace[ acpAgentSetupStatusText @ id, Except[ _String ] -> "" ]
        ]
    },
    If[ $FrontEnd =!= Null && text =!= "", CopyToClipboard @ text ];
    text
];

agentsCopyDetails // endDefinition;


(* "Get <agent>": the agent's download page *)
agentsGetAgent // beginDefinition;

agentsGetAgent[ id_String ] := With[ { url = agentsInstallURL @ id },
    If[ StringQ @ url, agentsOpenURL @ url ];
    url
];

agentsGetAgent // endDefinition;


agentsInstallURL // beginDefinition;
agentsInstallURL[ id_String ] := Replace[ Lookup[ agentsBuiltInDefinition @ id, "InstallURL", None ], Except[ _String ] -> None ];
agentsInstallURL // endDefinition;


agentsOpenURL // beginDefinition;
agentsOpenURL[ url_String ] := If[ $FrontEnd =!= Null, SystemOpen @ URL @ url ];
agentsOpenURL // endDefinition;


(* "Reset to default": the built-in agent's own command line and environment again. A custom agent's entry is its whole
   registration: only Remove (after its confirmation) deletes it. *)
agentsResetCommand // beginDefinition;

agentsResetCommand[ id_String ] /; agentsCustomQ @ id := Missing[ "NotBuiltIn", id ];

agentsResetCommand[ id_String ] := With[ { result = acpRemoveAgentConfigEntry @ id },
    acpRefreshAgentStatus[ ];
    If[ FailureQ @ result,
        agentsUpdate @ <| "Notice" -> agentsNotSavedMessage @ result |>,
        agentsUpdate @ <|
            "Panel"  -> <| "Agent" -> id, "Mode" -> If[ acpAgentStatus[ id ][ "State" ] === "Ready", "Edit", "Setup" ] |>,
            "Focus"  -> id,
            "Notice" -> None
        |>
    ];
    result
];

agentsResetCommand // endDefinition;


(* Removes a custom agent (after its confirmation) *)
agentsRemove // beginDefinition;

agentsRemove[ id_String ] := With[ { result = If[ agentsCustomQ @ id, acpRemoveAgentConfigEntry @ id, Missing[ "NotCustom", id ] ] },
    agentsUpdate @ <|
        "ConfirmRemove" -> None,
        If[ agentsPanelAgentQ[ $agentsStore, id ], "Panel" -> None, Nothing ],
        If[ $agentsStore[ "Focus" ] === id, "Focus" -> None, Nothing ],
        "Notice"        -> If[ FailureQ @ result, agentsNotSavedMessage @ result, None ]
    |>;
    result
];

agentsRemove // endDefinition;


agentsNotSavedMessage // beginDefinition;

agentsNotSavedMessage[ failure_Failure ] := acpLabel[
    "AgentsWindowErrorNotSaved",
    <| "file" -> agentsText @ Replace[ failure[ "File" ], Except[ _String ] -> "?" ] |>
];

agentsNotSavedMessage // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Form*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsOpenForm*)

(* The form for a new custom agent ("New"), a custom agent, or a built-in agent's own command line: its fields are set
   in the window's TaggingRules (the input fields show them), its icon in the store *)
agentsOpenForm // beginDefinition;

agentsOpenForm[ target_String ] := (
    agentsSetForm[ target, "Form" ];
    Replace[ agentsWindowOf[ ], nb_NotebookObject :> agentsScheduleFocus[ nb, target ] ];
    target
);

agentsOpenForm // endDefinition;


(* The form's fields and icon, and the panel that shows them: the form, or a custom agent's setup panel (the form once
   the agent's program is found, see agentsPanelView) *)
agentsSetForm // beginDefinition;

agentsSetForm[ target_String, mode: "Form" | "Setup" ] := (
    agentsSetFormFields @ agentsInitialFields @ target;
    agentsUpdate @ <|
        "Panel"         -> <| "Agent" -> target, "Mode" -> mode |>,
        "Focus"         -> If[ target === "New", None, target ],
        "Errors"        -> <| |>,
        "FormIcon"      -> If[ agentsCustomQ @ target, Lookup[ agentsEntry @ target, "Icon", None ], None ],
        "ConfirmRemove" -> None,
        "Notice"        -> None
    |>
);

agentsSetForm // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsInitialFields*)

(* The form's fields (strings) for a target: empty for "New" (on the host of the remote ACP window that the window was
   shown from, the store's "OwnerSSH", whose settings agentsFormSSH keeps); a custom agent's registration; a built-in
   agent's command line in use (its configured one, else the program found and its arguments) and the environment
   variables of its configuration (only the user's own: an agent's built-in environment can hold keys) *)
agentsInitialFields // beginDefinition;

agentsInitialFields[ "New" ] := With[ { host = acpSSHHostLabel @ $agentsStore[ "OwnerSSH" ] },
    <|
        "Name"        -> "",
        "Location"    -> If[ StringQ @ host, "Remote", "Local" ],
        "Host"        -> Replace[ host, Except[ _String ] -> "" ],
        "Program"     -> "",
        "Arguments"   -> "",
        "Environment" -> ""
    |>
];

agentsInitialFields[ id_String ] /; agentsCustomQ @ id := With[ { entry = agentsEntry @ id },
    <|
        "Name"        -> Replace[ Lookup[ entry, "Name", "" ], Except[ _String ] -> "" ],
        "Location"    -> If[ AssociationQ @ Lookup[ entry, "Remote", None ], "Remote", "Local" ],
        "Host"        -> Replace[ acpSSHHostLabel @ Lookup[ entry, "Remote", None ], Except[ _String ] -> "" ],
        "Program"     -> agentsCommandProgram @ entry,
        "Arguments"   -> acpFormatArguments @ agentsCommandArguments @ entry,
        "Environment" -> acpFormatEnvironment @ agentsEntryEnvironment @ entry
    |>
];

agentsInitialFields[ id_String ] := Module[ { entry, def, program, args },
    entry = agentsEntry @ id;
    def   = agentsBuiltInDefinition @ id;
    If[ ListQ @ Lookup[ entry, "Command", None ],
        program = agentsCommandProgram @ entry;
        args    = agentsCommandArguments @ entry,
        program = Replace[
            acpAgentStatus[ id ][ "Path" ],
            Except[ _String ] :> Replace[ Lookup[ def, "Executable", "" ], { File[ p_String ] :> p, Except[ _String ] -> "" } ]
        ];
        args = Replace[ Lookup[ def, "Arguments", { } ], Except[ { ___String } ] -> { } ]
    ];
    <|
        "Name"        -> acpAgentDisplayName @ id,
        "Location"    -> "Local",
        "Host"        -> "",
        "Program"     -> program,
        "Arguments"   -> acpFormatArguments @ args,
        "Environment" -> acpFormatEnvironment @ agentsEntryEnvironment @ entry
    |>
];

agentsInitialFields // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Fields*)

(* The form's fields live in the window's TaggingRules ({"ACPAgents", "Form"}), bound to its input fields *)
agentsSetFormFields // beginDefinition;

agentsSetFormFields[ fields_Association ] := With[ { nb = agentsWindowOf[ ] },
    If[ MatchQ[ nb, _NotebookObject ], CurrentValue[ nb, { TaggingRules, "ACPAgents", "Form" } ] = fields ];
    fields
];

agentsSetFormFields // endDefinition;


agentsFormFields // beginDefinition;

agentsFormFields[ nb_NotebookObject ] := Replace[
    If[ $FrontEnd === Null, None, Quiet @ CurrentValue[ nb, { TaggingRules, "ACPAgents", "Form" } ] ],
    { rules: { ___Rule } :> Association @ rules, as_Association :> as, _ -> <| |> }
];

agentsFormFields[ _ ] := <| |>;

agentsFormFields // endDefinition;


(* A field's text (missing or not a string: ""), with the front end's line breaks as newlines: in an input field,
   Return types \[IndentingNewLine] and Shift+Return \[LineSeparator] *)
agentsFieldText // beginDefinition;

agentsFieldText[ fields_Association, key_String ] := StringReplace[
    Replace[ Lookup[ fields, key, "" ], Except[ _String ] -> "" ],
    { "\r\n" -> "\n", "\r" -> "\n", "\[IndentingNewLine]" -> "\n", "\[LineSeparator]" -> "\n" }
];

agentsFieldText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsFormEntry*)

(* The configuration entry of the form's fields (see AgentConfig.wl's acpValidAgentEntryQ), or
   Failure["AgentsWindowInvalidForm", <| "Errors" -> <| field -> message |> |>]. target: "New", a custom agent or a
   built-in agent; icon: the form's icon (custom agents). Any program is refused if it is missing, has arguments in it
   or is a built-in agent's vendor program (agentsProgramError); then a local program must exist (as acpAgentStatus
   finds it; a name is looked up in PATH and the agent's install folders), a remote one is only checked for its
   syntax. *)
agentsFormEntry // beginDefinition;

agentsFormEntry[ target_String, fields_Association, icon_ ] := Module[
    { custom, remote, name, program, programError, args, env, host, ssh, errors },

    custom       = target === "New" || agentsCustomQ @ target;
    remote       = custom && agentsFieldText[ fields, "Location" ] === "Remote";
    name         = StringTrim @ agentsFieldText[ fields, "Name" ];
    program      = StringTrim @ agentsFieldText[ fields, "Program" ];
    programError = agentsProgramError @ program;
    args         = acpParseArguments @ agentsFieldText[ fields, "Arguments" ];
    env          = acpParseEnvironment @ agentsFieldText[ fields, "Environment" ];
    errors       = <| |>;

    If[ custom,
        Which[
            name === "", errors[ "Name" ] = acpLabel[ "AgentsWindowErrorNameRequired" ],
            StringLength @ name > $agentsMaxNameLength, errors[ "Name" ] = acpLabel[ "AgentsWindowErrorNameTooLong", <| "n" -> $agentsMaxNameLength |> ],
            StringContainsQ[ name, $agentsControlCharacter ], errors[ "Name" ] = acpLabel[ "AgentsWindowErrorNameInvalid" ]
        ]
    ];
    If[ FailureQ @ args, errors[ "Arguments" ] = agentsFailureText @ args ];
    If[ FailureQ @ env, errors[ "Environment" ] = agentsFailureText @ env ];
    If[ AssociationQ @ env && ! remote,
        With[ { error = agentsEnvironmentError[ env, $OperatingSystem ] }, If[ StringQ @ error, errors[ "Environment" ] = error ] ]
    ];

    If[ remote,
        host = StringTrim @ agentsFieldText[ fields, "Host" ];
        ssh  = agentsFormSSH[ target, host ];
        Which[
            host === "", errors[ "Host" ] = acpLabel[ "AgentsWindowErrorHostRequired" ],
            ! AssociationQ @ ssh, errors[ "Host" ] = acpLabel[ "AgentsWindowErrorHostInvalid" ]
        ];
        Which[
            StringQ @ programError, errors[ "Program" ] = programError,
            ! acpRemoteCommandLineQ @ Prepend[ Replace[ args, Except[ _List ] -> { } ], program ],
                errors[ "Program" ] = acpLabel[ "AgentsWindowErrorRemoteProgram" ]
        ],
        Which[
            StringQ @ programError, errors[ "Program" ] = programError,
            StringContainsQ[ program, $agentsControlCharacter ] || ! StringQ @ agentsFindProgram[ target, program ],
                errors[ "Program" ] = acpLabel[ "AgentsWindowErrorProgramNotFound", <| "program" -> agentsText @ program |> ]
        ]
    ];

    If[ errors =!= <| |>, Return[ Failure[ "AgentsWindowInvalidForm", <| "Errors" -> errors |> ], Module ] ];

    If[ custom,
        <|
            "Name" -> name,
            If[ AssociationQ @ icon, "Icon" -> icon, Nothing ],
            If[ remote, "Remote" -> ssh, Nothing ],
            "Command" -> Prepend[ args, program ],
            If[ env =!= <| |>, "Environment" -> env, Nothing ]
        |>,
        <| "Command" -> Prepend[ args, program ], If[ env =!= <| |>, "Environment" -> env, Nothing ] |>
    ]
];

agentsFormEntry // endDefinition;


(* The environment of a program on this computer that ACPLink can't pass (its splitEnvironment): on Windows, a value
   that contains "=" or starts or ends with a space (StartProcess drops or trims it, and there is no /bin/sh to pass it
   otherwise), which would make every start fail with only "Couldn't start". Gives the field's error, or None. A remote
   agent's launch script exports its values. os: $OperatingSystem. *)
agentsEnvironmentError // beginDefinition;

agentsEnvironmentError[ env_Association, "Windows" ] := With[
    { names = Keys @ Select[ env, StringContainsQ[ #, "=" ] || StringTrim @ # =!= # & ] },
    If[ names === { }, None, acpLabel[ "AgentsWindowErrorEnvironmentWindows", <| "names" -> StringRiffle[ names, ", " ] |> ] ]
];

agentsEnvironmentError[ _Association, _String ] := None;

agentsEnvironmentError // endDefinition;


(* The Program field's errors on any computer, or None: it is empty; it has arguments in it (a space before any path
   separator: "npx -y @scope/package", "node /path/index.js"; a path with spaces, "C:\Program Files\..." or
   "~/my agents/...", has a separator first); it is a built-in agent's vendor program (agentsVendorProgram). Before the
   local "not found" and the remote syntax checks: these are the more specific. A path followed by arguments
   ("/usr/bin/node index.js") is taken for a path (known gap). *)
agentsProgramError // beginDefinition;

agentsProgramError[ program_String ] := With[ { vendor = agentsVendorProgram @ program },
    Which[
        program === "",
            acpLabel[ "AgentsWindowErrorProgramRequired" ],
        StringStartsQ[ program, Except[ WhitespaceCharacter | "/" | "\\" ].. ~~ WhitespaceCharacter ],
            acpLabel[ "AgentsWindowErrorProgramArguments" ],
        AssociationQ @ vendor,
            acpLabel[ "AgentsWindowErrorVendorProgram", vendor ],
        True,
            None
    ]
];

agentsProgramError // endDefinition;


(* The built-in agent (Agents.wl's $acpAgents) whose "VendorCLI" a program is, by its file name (the last part of a
   path, without a Windows .exe, .cmd, .bat or .ps1 extension, in any case), as the error message's parameters:
   <| "program" -> the file name, "agent" -> the agent's name, "adapter" -> its ACP adapter (its "Setup"'s "Bin") |>; or
   None. The vendor's own program (Claude's "claude", Codex's "codex") doesn't speak ACP: started as an agent, it gives
   only a timeout, and Claude Code even takes the JSON-RPC requests for a prompt. *)
agentsVendorProgram // beginDefinition;

agentsVendorProgram[ program_String ] := Module[ { file, name },
    file = Last[ StringSplit[ program, "/" | "\\" ], "" ];
    name = ToLowerCase @ StringDelete[ file, RegularExpression[ "(?i)\\.(exe|cmd|bat|ps1)$" ] ];
    FirstCase[
        Values @ $acpAgents,
        def: KeyValuePattern @ {
            "VendorCLI" -> (cli_String /; ToLowerCase @ cli === name),
            "Setup"     -> KeyValuePattern[ "Bin" -> adapter_String ]
        } :> <| "program" -> agentsText @ file, "agent" -> Lookup[ def, "Name", "" ], "adapter" -> adapter |>,
        None
    ]
];

agentsVendorProgram // endDefinition;


(* The SSH settings of the host field: while the field still names the host of the agent being edited (a remote custom
   agent's, or for a new agent the remote ACP window's that the Agents window was shown from, the store's "OwnerSSH"),
   those settings (they can have options, e.g. a key file or ssh arguments, that the field does not show), else the
   field's (canonical, or None) *)
agentsFormSSH // beginDefinition;

agentsFormSSH[ target_String, host_String ] := With[
    {
        old = Which[
            agentsCustomQ @ target, acpAgentRemoteSSH @ target,
            target === "New"      , $agentsStore[ "OwnerSSH" ],
            True                  , None
        ]
    },
    If[ AssociationQ @ old && acpSSHHostLabel @ old === host,
        old,
        Replace[ Quiet @ acpSSHSettings @ host, Except[ _Association ] -> None ]
    ]
];

agentsFormSSH // endDefinition;


(* The program as the agent's status would find it: with a built-in agent's install folders *)
agentsFindProgram // beginDefinition;

agentsFindProgram[ target_String, program_String ] :=
    acpAgentProgram @ <| agentsBuiltInDefinition @ target, "Executable" -> program |>;

agentsFindProgram // endDefinition;


agentsFailureText // beginDefinition;
agentsFailureText[ failure_Failure ] := Replace[ failure[ "MessageTemplate" ], Except[ _String ] -> ToString @ failure[ "Tag" ] ];
agentsFailureText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsSave*)

(* Save: the form's entry is stored (a new custom agent gets a new ID) and the agent's card is scrolled into view (a new
   agent's is the last, often below the window's end); else the form shows its errors *)
agentsSave // beginDefinition;

agentsSave[ None, _ ] := Missing[ "NoForm" ];

agentsSave[ target_String, fields_Association ] := Module[ { entry, id, result },
    entry = agentsFormEntry[ target, fields, $agentsStore[ "FormIcon" ] ];
    If[ FailureQ @ entry,
        agentsUpdate @ <| "Errors" -> entry[ "Errors" ] |>;
        Return[ entry, Module ]
    ];
    id     = If[ target === "New", acpNewCustomAgentID[ ], target ];
    result = acpSetAgentConfigEntry[ id, entry ];
    If[ FailureQ @ result,
        agentsUpdate @ <| "Errors" -> <| "Save" -> agentsNotSavedMessage @ result |> |>;
        Return[ result, Module ]
    ];
    agentsUpdate @ <| "Panel" -> None, "Focus" -> id, "Errors" -> <| |>, "FormIcon" -> None |>;
    Replace[ agentsWindowOf[ ], nb_NotebookObject :> agentsScheduleFocus[ nb, id ] ];
    id
];

agentsSave // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Icon and Remote Program*)

(* "Choose image...": the image file is imported as the form's icon (FileNameSetter gives its path) *)
agentsChooseIcon // beginDefinition;

agentsChooseIcon[ file_String ] := With[ { icon = acpImportAgentIcon @ file },
    If[ AssociationQ @ icon,
        agentsUpdate @ <| "FormIcon" -> icon, "Errors" -> KeyDrop[ $agentsStore[ "Errors" ], "Icon" ] |>,
        agentsUpdate @ <| "Errors" -> <| $agentsStore[ "Errors" ], "Icon" -> acpLabel[ "AgentsWindowErrorNotAnImage" ] |> |>
    ];
    icon
];

agentsChooseIcon // endDefinition;


(* "Browse..." of a remote agent: FolderPicker.wl's file picker on the host of the form, over the Agents window,
   starting at the program's folder if the field has a path; the chosen file goes into the program field
   (agentsSetProgram, in the pump) *)
agentsBrowseRemote // beginDefinition;

agentsBrowseRemote[ nb_NotebookObject, fields_Association ] := Module[ { host, ssh, program },
    host = StringTrim @ agentsFieldText[ fields, "Host" ];
    ssh  = agentsFormSSH[ Replace[ agentsPanelTarget @ $agentsStore, None -> "New" ], host ];
    If[ ! AssociationQ @ ssh,
        agentsUpdate @ <| "Errors" -> <|
            $agentsStore[ "Errors" ],
            "Host" -> acpLabel[ If[ host === "", "AgentsWindowErrorHostRequired", "AgentsWindowErrorHostInvalid" ] ]
        |> |>;
        Return[ Missing[ "InvalidHost" ], Module ]
    ];
    agentsUpdate @ <| "Errors" -> KeyDrop[ $agentsStore[ "Errors" ], "Host" ] |>;
    program = StringTrim @ agentsFieldText[ fields, "Program" ];
    acpFolderPickerOpenFile[ nb, ssh, If[ acpRemoteProjectDirectoryQ @ program, program, "~" ], agentsSetProgram ]
];

agentsBrowseRemote[ _, _ ] := Missing[ "NoWindow" ];

agentsBrowseRemote // endDefinition;


(* The file picker's continuation (kept in its TaggingRules: only symbols that exist once Chatbook is loaded) *)
agentsSetProgram // beginDefinition;

agentsSetProgram[ path_String ] := With[ { nb = agentsWindowOf[ ] },
    If[ MatchQ[ nb, _NotebookObject ], CurrentValue[ nb, { TaggingRules, "ACPAgents", "Form", "Program" } ] = path ];
    agentsUpdate @ <| "Errors" -> KeyDrop[ $agentsStore[ "Errors" ], "Program" ] |>;
    acpPublish[ ];
    path
];

agentsSetProgram // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Agents*)
agentsCustomQ // beginDefinition;
agentsCustomQ[ id_String ] := StringMatchQ[ id, $agentsCustomIDPattern ];
agentsCustomQ[ _ ] := False;
agentsCustomQ // endDefinition;


(* An agent that Chatbook sets up with npm (AgentSetup.wl) *)
agentsNpmQ // beginDefinition;
agentsNpmQ[ id_String ] := AssociationQ @ Lookup[ agentsBuiltInDefinition @ id, "Setup", None ];
agentsNpmQ // endDefinition;


(* The definition in Agents.wl's $acpAgents (not the configured one), or <| |> *)
agentsBuiltInDefinition // beginDefinition;
agentsBuiltInDefinition[ id_String ] := Replace[ Lookup[ $acpAgents, id, <| |> ], Except[ _Association ] -> <| |> ];
agentsBuiltInDefinition // endDefinition;


(* The configuration entry, or <| |> *)
agentsEntry // beginDefinition;
agentsEntry[ id_String ] := Replace[ acpAgentConfigEntry @ id, Except[ _Association ] -> <| |> ];
agentsEntry // endDefinition;


agentsCommandProgram // beginDefinition;
agentsCommandProgram[ entry_Association ] := Replace[ Lookup[ entry, "Command", None ], { { p_String, ___ } :> p, _ -> "" } ];
agentsCommandProgram // endDefinition;

agentsCommandArguments // beginDefinition;
agentsCommandArguments[ entry_Association ] := Replace[ Lookup[ entry, "Command", None ], { { _String, a___String } :> { a }, _ -> { } } ];
agentsCommandArguments // endDefinition;

agentsEntryEnvironment // beginDefinition;
agentsEntryEnvironment[ entry_Association ] := Replace[ Lookup[ entry, "Environment", <| |> ], Except[ _Association ] -> <| |> ];
agentsEntryEnvironment // endDefinition;


(* Whether a built-in agent's configured command line is the adapter that Chatbook installed (AgentSetup.wl) *)
agentsManagedQ // beginDefinition;

agentsManagedQ[ id_String, entry_Association ] := agentsNpmQ @ id && MatchQ[
    Lookup[ entry, "Command", None ],
    { _String, adapter_String } /; adapter === acpAdapterEntry @ id
];

agentsManagedQ // endDefinition;


(* Text from the configuration file or the file system, for boxes *)
agentsText // beginDefinition;
agentsText[ s_String ] := acpNeutralizeLinearSyntax @ s;
agentsText[ other_ ] := other;
agentsText // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*View*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Colors*)
$agentsBackground     := LightDarkSwitched[ GrayLevel[ 0.965 ], GrayLevel[ 0.11 ] ];
$agentsCard           := LightDarkSwitched[ GrayLevel[ 1.0 ], GrayLevel[ 0.165 ] ];
$agentsCardFrame      := LightDarkSwitched[ GrayLevel[ 0.86 ], GrayLevel[ 0.27 ] ];
$agentsPanelBackground := LightDarkSwitched[ GrayLevel[ 0.98 ], GrayLevel[ 0.14 ] ];
$agentsErrorText      := acpColor[ "RedText" ];
$agentsSuccessText    := acpColor[ "GreenText" ];

$agentsTextStyle := {
    FontColor          -> $sessionsFont,
    FontFamily         -> "Source Sans Pro",
    FontSize           -> 13,
    PrivateFontOptions -> { "OperatorSubstitution" -> False }
};

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsContent*)

(* The list: the notice of a failed removal, a card per agent, and "Register new agent..." (or its form) *)
agentsContent // beginDefinition;

agentsContent[ ] := agentsContent[ $agentsStore, acpAgentIDs[ ] ];

(* The margins are a frame's, not the cell's: the cards' full width would not leave room for the cell's frame margins *)
agentsContent[ store_Association, ids_List ] := Framed[
    Column[
        Flatten @ {
            agentsNoticeView @ store[ "Notice" ],
            agentsCard[ #, store ] & /@ ids,
            agentsRegisterView @ store
        },
        Alignment -> Left,
        ItemSize  -> Full,
        Spacings  -> 0.7
    ],
    FrameMargins -> { { 14, 14 }, { 12, 14 } },
    FrameStyle   -> None,
    ImageSize    -> Full
];

agentsContent // endDefinition;


agentsNoticeView // beginDefinition;

agentsNoticeView[ notice_String ] := Framed[
    agentsWrappedText[ notice, acpColor[ "ErrorFont" ] ],
    Background     -> acpColor[ "ErrorBackground" ],
    FrameMargins   -> { { 10, 10 }, { 6, 6 } },
    FrameStyle     -> acpColor[ "ErrorFrame" ],
    ImageSize      -> Full,
    RoundingRadius -> 5
];

agentsNoticeView[ _ ] := Nothing;

agentsNoticeView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsCard*)

(* An agent: its row, and below it the open panel or a removal's confirmation. The card of the focused agent, or of
   the one with an open panel, has the accent color's frame. *)
agentsCard // beginDefinition;

agentsCard[ id_String, store_Association ] := Module[ { info, panel, focused, body },
    info    = agentsInfo @ id;
    panel   = If[ agentsPanelAgentQ[ store, id ], store[ "Panel", "Mode" ], None ];
    focused = store[ "Focus" ] === id || panel =!= None;
    body    = Which[
        store[ "ConfirmRemove" ] === id, agentsConfirmRemoveView @ info,
        StringQ @ panel                , agentsPanelView[ info, panel, store ],
        True                           , None
    ];
    agentsCardFrame[
        If[ body === None, agentsRow[ info, True ], Column[ { agentsRow[ info, False ], body }, Alignment -> Left, ItemSize -> Full, Spacings -> 0.8 ] ],
        focused,
        "ACPAgentsCard-" <> id
    ]
];

agentsCard // endDefinition;


agentsCardFrame // beginDefinition;

agentsCardFrame[ content_, focused_, boxID_String ] := Framed[
    content,
    Background     -> $agentsCard,
    BoxID          -> boxID,
    FrameMargins   -> { { 12, 10 }, { 9, 9 } },
    FrameStyle     -> Directive[ AbsoluteThickness[ 1 ], If[ TrueQ @ focused, $sessionsAccent, $agentsCardFrame ] ],
    ImageSize      -> Full,
    RoundingRadius -> 6
];

agentsCardFrame // endDefinition;


(* What a card shows about an agent *)
agentsInfo // beginDefinition;

agentsInfo[ id_String ] := With[ { entry = agentsEntry @ id, setup = acpAgentSetupState @ id },
    <|
        "ID"      -> id,
        "Name"    -> agentsText @ acpAgentDisplayName @ id,
        "Status"  -> acpAgentStatus @ id,
        "Entry"   -> entry,
        "Custom"  -> agentsCustomQ @ id,
        "Npm"     -> agentsNpmQ @ id,
        "Managed" -> agentsManagedQ[ id, entry ],
        "Setup"   -> setup,
        "Running" -> acpAgentSetupRunningQ @ id
    |>
];

agentsInfo // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsRow*)

(* The icon and the name (both muted if the agent is not set up), the status line and, unless a panel is open below it
   (buttons: False), the buttons *)
agentsRow // beginDefinition;

agentsRow[ info_Association, buttons_ ] := With[ { muted = info[ "Status", "State" ] === "NotSetUp" && ! TrueQ @ info[ "Running" ] },
    Grid[
        { {
            agentsIcon[ info[ "ID" ], muted ],
            Column[
                {
                    Style[
                        info[ "Name" ],
                        FontSize        -> 14,
                        FontWeight      -> "DemiBold",
                        FontColor       -> If[ muted, $sessionsMuted, $sessionsFont ],
                        LineBreakWithin -> False
                    ],
                    agentsStatusView @ info
                },
                Alignment -> Left,
                Spacings  -> 0.1
            ],
            Item[ "", ItemSize -> Fit ],
            If[ TrueQ @ buttons, agentsRowButtons @ info, "" ]
        } },
        Alignment -> { Left, Center },
        Spacings  -> { { 0, 0.9, 0, 0.5 }, 0 }
    ]
];

agentsRow // endDefinition;


agentsIcon // beginDefinition;

agentsIcon[ id_String, muted_ ] := Pane[
    If[ TrueQ @ muted,
        Overlay[
            {
                acpAgentIcon[ id, $agentsIconSize ],
                Graphics[
                    { $agentsCard, Opacity[ 0.6 ], Rectangle[ { 0, 0 }, { 1, 1 } ] },
                    ImageSize        -> { $agentsIconSize, $agentsIconSize },
                    ImagePadding     -> 0,
                    PlotRange        -> { { 0, 1 }, { 0, 1 } },
                    PlotRangePadding -> 0
                ]
            },
            Alignment -> Center
        ],
        acpAgentIcon[ id, $agentsIconSize ]
    ],
    Alignment -> { Center, Center },
    ImageSize -> { $agentsIconSize + 4, $agentsIconSize + 4 }
];

agentsIcon // endDefinition;


(* The muted status line (a shortened path has the whole one in its tooltip) *)
agentsStatusView // beginDefinition;

agentsStatusView[ info_Association ] := Replace[
    agentsStatusText @ info,
    {
        { text_String, tip_ } :> agentsStatusLine[ text, tip, $sessionsMuted ],
        { text_String, tip_, color_ } :> agentsStatusLine[ text, tip, color ]
    }
];

agentsStatusView // endDefinition;


agentsStatusLine // beginDefinition;

agentsStatusLine[ text_String, tip_, color_ ] := With[ { line = Style[ text, FontSize -> 12, FontColor -> color, LineBreakWithin -> False ] },
    If[ StringQ @ tip, Tooltip[ line, tip ], line ]
];

agentsStatusLine // endDefinition;


(* { text, tooltip or None } or { text, tooltip, color } (pure but for acpLabel) *)
agentsStatusText // beginDefinition;

agentsStatusText[ info_Association ] := Module[ { status, path, short },
    status = info[ "Status" ];
    path   = Replace[ status[ "Path" ], Except[ _String ] -> None ];
    short  = If[ StringQ @ path, agentsText @ acpAbbreviatePath[ path, $agentsPathLength ], None ];
    Which[
        TrueQ @ info[ "Running" ],
            { acpLabel[ "AgentsWindowStatusSettingUp" ], None, $sessionsAccent },
        status[ "State" ] === "Remote",
            {
                acpLabel[ "AgentsWindowStatusRemote", <| "host" -> acpRemoteDisplayName @ Replace[ acpSSHHostLabel @ acpAgentRemoteSSH @ info[ "ID" ], Except[ _String ] -> "?" ] |> ],
                If[ StringQ @ path, agentsText @ path, None ]
            },
        status[ "State" ] === "NotSetUp" && ListQ @ Lookup[ info[ "Entry" ], "Command", None ],
            With[ { program = agentsCommandProgram @ info[ "Entry" ] },
                { acpLabel[ "AgentsWindowStatusMissing", <| "path" -> agentsText @ acpAbbreviatePath[ program, $agentsPathLength ] |> ], agentsText @ program, $agentsErrorText }
            ],
        status[ "State" ] === "NotSetUp",
            { acpLabel[ "AgentsWindowStatusNotSetUp" ], None },
        TrueQ @ info[ "Custom" ] || status[ "Detail" ] === "Detected",
            { Replace[ short, None -> "" ], If[ short =!= path, agentsText @ path, None ] },
        TrueQ @ info[ "Managed" ],
            { acpLabel[ "AgentsWindowStatusInstalled" ], agentsText @ path },
        True,
            { acpLabel[ "AgentsWindowStatusCustomCommand" ], agentsText @ path }
    ]
];

agentsStatusText // endDefinition;


(* Custom agents: Edit and Remove; built-in agents: "Set up..." or Edit *)
agentsRowButtons // beginDefinition;

agentsRowButtons[ info_Association ] := With[ { id = info[ "ID" ] },
    Which[
        TrueQ @ info[ "Custom" ],
            Row[
                {
                    agentsButton[ acpLabel[ "AgentsWindowEdit" ], "Secondary", { "Edit", id }, "ACPAgentsEdit-" <> id ],
                    agentsButton[ acpLabel[ "AgentsWindowRemove" ], "Secondary", { "Remove", id }, "ACPAgentsRemove-" <> id ]
                },
                Spacer[ 4 ]
            ],
        info[ "Status", "State" ] === "NotSetUp" || TrueQ @ info[ "Running" ],
            agentsButton[ acpLabel[ "AgentsWindowSetUp" ], "Primary", { "SetUp", id }, "ACPAgentsSetUp-" <> id ],
        True,
            agentsButton[ acpLabel[ "AgentsWindowEdit" ], "Secondary", { "Edit", id }, "ACPAgentsEdit-" <> id ]
    ]
];

agentsRowButtons // endDefinition;


(* "Remove <name>?" with Remove and Cancel *)
agentsConfirmRemoveView // beginDefinition;

agentsConfirmRemoveView[ info_Association ] := Framed[
    Grid[
        { {
            Style[ acpLabel[ "AgentsWindowRemoveConfirm", <| "agent" -> info[ "Name" ] |> ], FontColor -> acpColor[ "ErrorFont" ] ],
            Item[ "", ItemSize -> Fit ],
            agentsButton[ acpLabel[ "AgentsWindowRemove" ], "Danger", { "ConfirmRemove", info[ "ID" ] }, "ACPAgentsRemoveConfirm-" <> info[ "ID" ] ],
            agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "CancelRemove" }, "ACPAgentsRemoveCancel-" <> info[ "ID" ] ]
        } },
        Alignment -> { Left, Center },
        Spacings  -> { { 0, 0, 0, 0.4 }, 0 }
    ],
    Background     -> acpColor[ "ErrorBackground" ],
    FrameMargins   -> { { 8, 6 }, { 4, 4 } },
    FrameStyle     -> acpColor[ "ErrorFrame" ],
    ImageSize      -> Full,
    RoundingRadius -> 4
];

agentsConfirmRemoveView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsPanelView*)

(* The panel under a row: "Setup" (an npm agent's install, or where to get another agent; a ready agent whose setup is
   idle shows its "Edit" panel instead), "Edit" (a ready built-in agent's command line) or "Form" *)
agentsPanelView // beginDefinition;

agentsPanelView[ info_Association, "Form", store_Association ] := agentsFormView[ info[ "ID" ], store ];

(* A custom agent's setup panel (agentsSetFocus): "not found" while its program is missing, then its form (never the
   Edit panel of a built-in agent, whose "Reset to default" would delete the custom agent) *)
agentsPanelView[ info_Association, "Setup" | "Edit", store_Association ] /; TrueQ @ info[ "Custom" ] :=
    If[ info[ "Status", "State" ] === "NotSetUp", agentsGetView @ info, agentsFormView[ info[ "ID" ], store ] ];

agentsPanelView[ info_Association, "Setup", store_Association ] := Which[
    TrueQ @ info[ "Npm" ] && (info[ "Status", "State" ] =!= "Ready" || info[ "Setup", "State" ] =!= "Idle"),
        agentsNpmSetupView @ info,
    info[ "Status", "State" ] === "Ready",
        agentsEditView @ info,
    True,
        agentsGetView @ info
];

agentsPanelView[ info_Association, "Edit", store_Association ] := If[ info[ "Status", "State" ] === "Ready",
    agentsEditView @ info,
    agentsPanelView[ info, "Setup", store ]
];

agentsPanelView[ _, _, _ ] := Nothing;

agentsPanelView // endDefinition;


(* An npm agent's setup, by the state of AgentSetup.wl's setup. A finished setup's record stays for the session: once
   the agent is no longer ready (its command line was reset, its files are gone), the setup is offered again. *)
agentsNpmSetupView // beginDefinition;

agentsNpmSetupView[ info_Association ] := Module[ { id, state },
    id    = info[ "ID" ];
    state = info[ "Setup", "State" ];
    If[ state === "Done" && info[ "Status", "State" ] =!= "Ready", state = "Idle" ];
    Switch[ state,
        "CheckingNode" | "DownloadingNode" | "Installing",
            agentsPanelColumn @ {
                agentsProgressView @ id,
                agentsButtonRow @ { agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "CancelSetup", id }, "ACPAgentsCancelSetup-" <> id ] }
            },
        "NeedsNode",
            agentsPanelColumn @ {
                agentsPanelText @ acpAgentSetupStatusText @ id,
                agentsButtonRow @ {
                    agentsButton[ acpLabel[ "AgentsWindowInstallNode" ], "Primary", { "InstallNode", id }, "ACPAgentsInstallNode-" <> id ],
                    agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "CancelSetup", id }, "ACPAgentsCancelSetup-" <> id ]
                }
            },
        "Failed",
            agentsPanelColumn @ {
                agentsErrorBox @ acpAgentSetupStatusText @ id,
                agentsButtonRow @ {
                    agentsButton[ acpLabel[ "AgentsWindowTryAgain" ], "Primary", { "Install", id }, "ACPAgentsInstall-" <> id ],
                    agentsButton[ acpLabel[ "AgentsWindowCopyDetails" ], "Secondary", { "CopyDetails", id }, "ACPAgentsCopyDetails-" <> id ],
                    agentsButton[ acpLabel[ "AgentsWindowClose" ], "Secondary", { "ClosePanel" }, "ACPAgentsClosePanel-" <> id ]
                }
            },
        "Done",
            agentsPanelColumn @ {
                agentsPanelText[ acpAgentSetupStatusText @ id, $agentsSuccessText ],
                agentsSignInHint @ id,
                agentsButtonRow @ { agentsButton[ acpLabel[ "AgentsWindowClose" ], "Secondary", { "ClosePanel" }, "ACPAgentsClosePanel-" <> id ] }
            },
        _, (* "Idle", "Cancelled" *)
            agentsPanelColumn @ {
                If[ state === "Cancelled", agentsPanelText[ acpAgentSetupStatusText @ id, $sessionsMuted ], Nothing ],
                agentsPanelText @ acpLabel[ "AgentsWindowSetupIntro", <| "agent" -> info[ "Name" ], "size" -> adapterDiskSpace @ id |> ],
                agentsButtonRow @ {
                    agentsButton[ acpLabel[ "AgentsWindowInstall" ], "Primary", { "Install", id }, "ACPAgentsInstall-" <> id ],
                    agentsResetButton @ info,
                    agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "ClosePanel" }, "ACPAgentsClosePanel-" <> id ]
                },
                agentsLink[ acpLabel[ "AgentsWindowOwnCommand" ], { "OwnCommand", id }, "ACPAgentsOwnCommand-" <> id ]
            }
    ]
];

agentsNpmSetupView // endDefinition;


(* A running setup: its message and a progress bar while Node.js downloads, else an indeterminate indicator. Its own
   Dynamic tracks the setups' symbol, so that the download's progress does not re-render the list. *)
agentsProgressView // beginDefinition;

agentsProgressView[ id_String ] := agentsProgressView[ acpAgentSetupSymbol[ ], id ];

agentsProgressView[ HoldComplete[ u_Symbol ], id_String ] := Dynamic[
    u;
    Needs[ "Wolfram`Chatbook`" -> None ];
    agentsProgressContent @ id,
    TrackedSymbols :> { u }
];

agentsProgressView // endDefinition;


agentsProgressContent // beginDefinition;

agentsProgressContent[ id_String ] := With[ { record = acpAgentSetupState @ id },
    Column[
        {
            Style[ Replace[ acpAgentSetupStatusText @ id, Except[ _String ] -> "" ], FontSize -> 12, FontColor -> $sessionsFont ],
            If[ NumberQ @ record[ "Progress" ] && record[ "Phase" ] === "Archive",
                ProgressIndicator[ record[ "Progress" ], ImageSize -> { 220, 8 } ],
                ProgressIndicator[ Appearance -> "Percolate", ImageSize -> { 60, 8 } ]
            ]
        },
        Alignment -> Left,
        Spacings  -> 0.5
    ]
];

agentsProgressContent // endDefinition;


(* OpenCode, Antigravity or a custom agent, not found: where to get them, how to sign in, and "Locate..." *)
agentsGetView // beginDefinition;

agentsGetView[ info_Association ] := With[ { id = info[ "ID" ] },
    agentsPanelColumn @ {
        agentsPanelText @ acpLabel[ "AgentsWindowNotFound", <| "agent" -> info[ "Name" ] |> ],
        agentsSignInHint @ id,
        agentsButtonRow @ {
            If[ StringQ @ agentsInstallURL @ id,
                agentsButton[ acpLabel[ "AgentsWindowGetAgent", <| "agent" -> info[ "Name" ] |> ], "Primary", { "GetAgent", id }, "ACPAgentsGetAgent-" <> id ],
                Nothing
            ],
            agentsButton[ acpLabel[ "AgentsWindowLocate" ], "Secondary", { "OwnCommand", id }, "ACPAgentsLocate-" <> id ],
            agentsResetButton @ info,
            agentsButton[ acpLabel[ "AgentsWindowCheckAgain" ], "Secondary", { "Refresh" }, "ACPAgentsRefresh-" <> id ],
            agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "ClosePanel" }, "ACPAgentsClosePanel-" <> id ]
        }
    }
];

agentsGetView // endDefinition;


(* A ready built-in agent: the command line it starts (environment variables by name only), and the ways to change it *)
agentsEditView // beginDefinition;

agentsEditView[ info_Association ] := Module[ { id, entry, env },
    id    = info[ "ID" ];
    entry = info[ "Entry" ];
    env   = Keys @ agentsEntryEnvironment @ entry;
    agentsPanelColumn @ {
        Column[
            {
                Style[ acpLabel[ "AgentsWindowCommandLine" ], FontSize -> 12, FontColor -> $sessionsMuted ],
                agentsCommandView @ agentsCommandLine @ info,
                If[ env === { },
                    Nothing,
                    Style[ acpLabel[ "AgentsWindowEnvironmentNames", <| "names" -> agentsText @ StringRiffle[ env, ", " ] |> ], FontSize -> 12, FontColor -> $sessionsMuted ]
                ]
            },
            Alignment -> Left,
            Spacings  -> 0.3
        ],
        agentsButtonRow @ {
            agentsButton[ acpLabel[ "AgentsWindowOwnCommand" ], "Secondary", { "OwnCommand", id }, "ACPAgentsOwnCommand-" <> id ],
            If[ entry =!= <| |> && ! TrueQ @ info[ "Managed" ] && ! TrueQ @ info[ "Custom" ], agentsResetButton @ id, Nothing ],
            (* Only for the adapter that Chatbook installed: for another command line, the setup would replace it *)
            If[ TrueQ @ info[ "Managed" ],
                Tooltip[
                    agentsButton[ acpLabel[ "AgentsWindowUpdate" ], "Secondary", { "Install", id }, "ACPAgentsUpdate-" <> id ],
                    acpLabel[ "AgentsWindowUpdateTooltip" ]
                ],
                Nothing
            ],
            agentsButton[ acpLabel[ "AgentsWindowClose" ], "Secondary", { "ClosePanel" }, "ACPAgentsClosePanel-" <> id ]
        }
    }
];

agentsEditView // endDefinition;


(* "Reset to default" (agentsResetCommand). For a panel (info): only a built-in agent with a command line of the user's
   own; when its program is gone, "Check again" can't help (the configured command line is used, not the one found) *)
agentsResetButton // beginDefinition;

agentsResetButton[ id_String ] :=
    agentsButton[ acpLabel[ "AgentsWindowResetDefault" ], "Secondary", { "ResetCommand", id }, "ACPAgentsResetCommand-" <> id ];

agentsResetButton[ info_Association ] := If[ ! TrueQ @ info[ "Custom" ] && ListQ @ Lookup[ info[ "Entry" ], "Command", None ],
    agentsResetButton @ info[ "ID" ],
    Nothing
];

agentsResetButton // endDefinition;


(* The command line a ready built-in agent starts: its configured one, else the program found with its arguments *)
agentsCommandLine // beginDefinition;

agentsCommandLine[ info_Association ] := Module[ { entry, path },
    entry = info[ "Entry" ];
    If[ ListQ @ Lookup[ entry, "Command", None ],
        Prepend[ agentsCommandArguments @ entry, agentsCommandProgram @ entry ],
        path = Replace[ info[ "Status", "Path" ], Except[ _String ] -> "" ];
        Prepend[ Replace[ Lookup[ agentsBuiltInDefinition @ info[ "ID" ], "Arguments", { } ], Except[ { ___String } ] -> { } ], path ]
    ]
];

agentsCommandLine // endDefinition;


agentsCommandView // beginDefinition;

agentsCommandView[ command: { __String } ] := Framed[
    Style[ agentsText @ acpFormatArguments @ command, FontFamily -> "Source Code Pro", FontSize -> 11, FontColor -> $sessionsFont ],
    Background     -> $agentsPanelBackground,
    FrameMargins   -> { { 6, 6 }, { 3, 3 } },
    FrameStyle     -> $agentsCardFrame,
    ImageSize      -> Full,
    RoundingRadius -> 3
];

agentsCommandView // endDefinition;


(* "To sign in, run "agy --login" in a terminal." (agents with a SignInCommand) *)
(* The disk space of an installed adapter in MB, with its own copy of the agent (the "DiskSpace" of its "Setup") *)
adapterDiskSpace // beginDefinition;
adapterDiskSpace[ id_String ] := Replace[
    Lookup[ Replace[ acpAgentProperty[ id, "Setup" ], Except[ _Association ] -> <| |> ], "DiskSpace", None ],
    Except[ _Integer ] -> 400
];
adapterDiskSpace // endDefinition;


agentsSignInHint // beginDefinition;

agentsSignInHint[ id_String ] := Replace[
    Lookup[ agentsBuiltInDefinition @ id, "SignInCommand", None ],
    {
        command_String :> agentsPanelText[ acpLabel[ "AgentsWindowSignInHint", <| "command" -> command |> ], $sessionsMuted ],
        _ :> Nothing
    }
];

agentsSignInHint // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsRegisterView*)

(* "Register new agent..." at the end of the list, or the form of a new agent in a card of its own *)
agentsRegisterView // beginDefinition;

agentsRegisterView[ store_Association ] := If[ agentsPanelModeQ[ store, "New", "Form" ],
    agentsCardFrame[
        Column[
            {
                Column[
                    {
                        Style[ acpLabel[ "AgentsWindowFormNewTitle" ], FontSize -> 14, FontWeight -> "DemiBold", FontColor -> $sessionsFont ],
                        Style[ acpLabel[ "AgentsWindowFormNewHint" ], FontSize -> 12, FontColor -> $sessionsMuted ]
                    },
                    Alignment -> Left,
                    Spacings  -> 0.1
                ],
                agentsFormView[ "New", store ]
            },
            Alignment -> Left,
            ItemSize  -> Full,
            Spacings  -> 0.9
        ],
        True,
        "ACPAgentsCard-New"
    ],
    Pane[
        agentsLink[ "+ " <> acpLabel[ "AgentsWindowRegister" ], { "Register" }, "ACPAgentsRegister" ],
        FrameMargins -> { { 4, 4 }, { 2, 2 } }
    ]
];

agentsRegisterView // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*agentsFormView*)

(* The form: Name, Icon and Location (custom agents), Host (remote agents), Program with Browse..., Arguments and
   Environment, each field's error under it, and Save and Cancel. The input fields are bound to the window's
   TaggingRules in the front end; Return in a one-line field saves, Escape closes the form. The rows that depend on the
   location switch in the front end (PaneSelector on the Location field). *)
agentsFormView // beginDefinition;

agentsFormView[ target_String, store_Association ] := Module[ { custom, errors },
    custom = target === "New" || agentsCustomQ @ target;
    errors = Replace[ store[ "Errors" ], Except[ _Association ] -> <| |> ];
    Column[
        Flatten @ {
            If[ custom,
                {
                    agentsFormRow[ acpLabel[ "AgentsWindowFormName" ], agentsFormField[ "Name", "", "ACPAgentsFormName" ], None, errors[ "Name" ] ],
                    agentsFormRow[ acpLabel[ "AgentsWindowFormIcon" ], agentsIconChooser @ store[ "FormIcon" ], None, errors[ "Icon" ] ],
                    agentsLocationRows @ errors[ "Host" ]
                },
                agentsPanelText[ acpLabel[ "AgentsWindowFormOwnHint", <| "agent" -> agentsText @ acpAgentDisplayName @ target |> ], $sessionsMuted ]
            ],
            agentsFormRow[
                acpLabel[ "AgentsWindowFormProgram" ],
                agentsFormField[ "Program", acpLabel[ "AgentsWindowFormProgramHint" ], "ACPAgentsFormProgram" ],
                If[ custom, agentsBrowseChooser[ ], agentsLocalBrowse[ ] ],
                errors[ "Program" ]
            ],
            agentsFormRow[
                acpLabel[ "AgentsWindowFormArguments" ],
                agentsFormField[ "Arguments", acpLabel[ "AgentsWindowFormArgumentsHint" ], "ACPAgentsFormArguments" ],
                None,
                errors[ "Arguments" ]
            ],
            agentsFormRow[
                acpLabel[ "AgentsWindowFormEnvironment" ],
                agentsEnvironmentField[ ],
                None,
                errors[ "Environment" ]
            ],
            If[ StringQ @ errors[ "Save" ], agentsErrorBox @ errors[ "Save" ], Nothing ],
            agentsButtonRow @ {
                agentsSaveButton[ ],
                agentsButton[ acpLabel[ "AgentsWindowCancel" ], "Secondary", { "ClosePanel" }, "ACPAgentsFormCancel" ]
            }
        },
        Alignment -> Left,
        ItemSize  -> Full,
        Spacings  -> 0.55
    ]
];

agentsFormView // endDefinition;


(* A labeled row: label, the field (the free width), an optional control after it, and the field's error under it *)
agentsFormRow // beginDefinition;

agentsFormRow[ label_String, field_, extra_, error_ ] := Column[
    {
        Grid[
            { {
                Pane[ Style[ label, FontSize -> 12, FontColor -> $sessionsMuted ], ImageSize -> { $agentsLabelWidth, Automatic } ],
                Item[ field, ItemSize -> Fit ],
                If[ extra === None, Nothing, extra ]
            } },
            Alignment -> { Left, Center },
            Spacings  -> { 0, 0 }
        ],
        If[ StringQ @ error,
            Pane[
                agentsWrappedText[ error, $agentsErrorText ],
                FrameMargins -> { { $agentsLabelWidth, 0 }, { 0, 0 } },
                ImageSize    -> Full
            ],
            Nothing
        ]
    },
    Alignment -> Left,
    ItemSize  -> Full,
    Spacings  -> 0.2
];

agentsFormRow // endDefinition;


(* A one-line field bound to {"ACPAgents", "Form", key} of the window's TaggingRules: Return saves, Escape closes the
   form *)
agentsFormField // beginDefinition;

agentsFormField[ key_String, hint_String, boxID_String ] := Replace[
    { acpActionCode[ "AgentsWindow", "Save", EvaluationNotebook[ ] ], acpActionCode[ "AgentsWindow", "Escape" ] },
    { Hold[ save_ ], Hold[ escape_ ] } :> EventHandler[
        InputField[
            Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", key } ],
            String,
            BaseStyle        -> { FontFamily -> "Source Sans Pro", FontSize -> 13, LineBreakWithin -> False, AutoSpacing -> False },
            BoxID            -> boxID,
            ContinuousAction -> True,
            FieldHint        -> hint,
            ImageSize        -> { Full, Automatic }
        ],
        { "ReturnKeyDown" :> save, "EscapeKeyDown" :> escape },
        PassEventsDown -> True,
        PassEventsUp   -> False
    ]
];

agentsFormField // endDefinition;


(* NAME=value lines: Return makes a new line; Escape closes the form *)
agentsEnvironmentField // beginDefinition;

agentsEnvironmentField[ ] := Replace[
    acpActionCode[ "AgentsWindow", "Escape" ],
    Hold[ escape_ ] :> EventHandler[
        InputField[
            Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", "Environment" } ],
            String,
            BaseStyle        -> { FontFamily -> "Source Code Pro", FontSize -> 11, AutoSpacing -> False },
            BoxID            -> "ACPAgentsFormEnvironment",
            ContinuousAction -> True,
            FieldHint        -> acpLabel[ "AgentsWindowFormEnvironmentHint" ],
            FieldSize        -> { { 1, Infinity }, { 3, 8 } },
            ImageSize        -> { Full, Automatic },
            ReturnEntersInput -> False
        ],
        { "EscapeKeyDown" :> escape },
        PassEventsDown -> True,
        PassEventsUp   -> False
    ]
];

agentsEnvironmentField // endDefinition;


(* This computer | Another computer (SSH), bound to the Location field. Method -> "Active" makes each label a setter of
   its option too (a SetterBox with Appearance -> None, bound to the same field, so a click on it is front end only):
   without it only the radio buttons take clicks. *)
agentsLocationChooser // beginDefinition;

agentsLocationChooser[ ] := RadioButtonBar[
    Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", "Location" } ],
    {
        "Local"  -> Style[ acpLabel[ "AgentsWindowFormLocal" ], FontSize -> 12, FontColor -> $sessionsFont ],
        "Remote" -> Style[ acpLabel[ "AgentsWindowFormRemote" ], FontSize -> 12, FontColor -> $sessionsFont ]
    },
    BaseStyle -> $agentsTextStyle,
    Method    -> "Active"
];

agentsLocationChooser // endDefinition;


(* The Location row, and the Host row under it while the Location field is "Remote" (switched in the front end). One
   selector shows either: a hidden Host row of its own would still take a line's height. *)
agentsLocationRows // beginDefinition;

agentsLocationRows[ hostError_ ] := With[
    { location = agentsFormRow[ acpLabel[ "AgentsWindowFormLocation" ], agentsLocationChooser[ ], None, None ] },
    PaneSelector[
        {
            "Remote" -> Column[
                {
                    location,
                    agentsFormRow[
                        acpLabel[ "AgentsWindowFormHost" ],
                        agentsFormField[ "Host", acpLabel[ "AgentsWindowFormHostHint" ], "ACPAgentsFormHost" ],
                        None,
                        hostError
                    ]
                },
                Alignment -> Left,
                ItemSize  -> Full,
                Spacings  -> 0.55
            ]
        },
        Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", "Location" } ],
        location,
        ImageSize -> Automatic
    ]
];

agentsLocationRows // endDefinition;


(* Browse... of a custom agent: the front end's file dialog for a local program, the file picker for a remote one *)
agentsBrowseChooser // beginDefinition;

agentsBrowseChooser[ ] := PaneSelector[
    { "Remote" -> agentsRemoteBrowse[ ] },
    Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", "Location" } ],
    agentsLocalBrowse[ ],
    ImageSize -> Automatic
];

agentsBrowseChooser // endDefinition;


(* The front end's file dialog, which sets the Program field itself (no kernel) *)
agentsLocalBrowse // beginDefinition;

agentsLocalBrowse[ ] := Pane[
    FileNameSetter[
        Dynamic @ CurrentValue[ FrontEnd`EvaluationNotebook[ ], { TaggingRules, "ACPAgents", "Form", "Program" } ],
        "Open",
        Appearance  -> sessionsButtonLabel[ acpLabel[ "AgentsWindowFormBrowse" ], "Secondary" ],
        WindowTitle -> acpLabel[ "AgentsWindowFormChooseProgramTitle" ]
    ],
    FrameMargins -> { { 6, 0 }, { 0, 0 } }
];

agentsLocalBrowse // endDefinition;


agentsRemoteBrowse // beginDefinition;

agentsRemoteBrowse[ ] := Replace[
    acpActionCode[ "AgentsWindow", "BrowseRemote", EvaluationNotebook[ ] ],
    Hold[ code_ ] :> Pane[
        Button[
            sessionsButtonLabel[ acpLabel[ "AgentsWindowFormBrowse" ], "Secondary" ],
            code,
            Appearance -> "Suppressed",
            BoxID      -> "ACPAgentsFormBrowseRemote",
            Method     -> "Preemptive"
        ],
        FrameMargins -> { { 6, 0 }, { 0, 0 } }
    ]
];

agentsRemoteBrowse // endDefinition;


(* The icon's preview, "Choose image..." (the front end's file dialog gives the kernel the file) and Remove *)
agentsIconChooser // beginDefinition;

agentsIconChooser[ icon_ ] := Row[
    {
        Framed[
            Pane[ agentsIconPreview @ icon, ImageSize -> { $agentsIconSize, $agentsIconSize }, Alignment -> { Center, Center } ],
            Background     -> $agentsPanelBackground,
            FrameMargins   -> 2,
            FrameStyle     -> $agentsCardFrame,
            RoundingRadius -> 3
        ],
        FileNameSetter[
            Dynamic[
                "",
                Function[ Needs[ "Wolfram`Chatbook`" -> None ]; Symbol[ "Wolfram`Chatbook`ChatbookAction" ][ "ACP", "AgentsWindow", "ChooseIcon", # ] ]
            ],
            "Open",
            $agentsIconFilters,
            Appearance  -> sessionsButtonLabel[ acpLabel[ "AgentsWindowFormChooseImage" ], "Secondary" ],
            WindowTitle -> acpLabel[ "AgentsWindowFormChooseIconTitle" ]
        ],
        If[ AssociationQ @ icon,
            agentsButton[ acpLabel[ "AgentsWindowRemove" ], "Secondary", { "RemoveIcon" }, "ACPAgentsFormRemoveIcon" ],
            Nothing
        ]
    },
    Spacer[ 6 ]
];

agentsIconChooser // endDefinition;


(* The form's icon (the kernel's own image of the PNG that acpImportAgentIcon made), or the generic icon *)
agentsIconPreview // beginDefinition;

agentsIconPreview[ KeyValuePattern[ "PNG" -> png_String ] ] := Replace[
    Quiet @ ImportByteArray[ BaseDecode @ png, "PNG" ],
    {
        image_? ImageQ :> Image[ image, ImageSize -> $agentsIconSize ],
        _ :> agentsIconPreview @ None
    }
];

(* The size is inserted: DynamicBox holds its argument, and the front end can't evaluate the symbol *)
agentsIconPreview[ _ ] := With[ { size = $agentsIconSize },
    RawBoxes @ DynamicBox[ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ACPAgentIconGeneric" ][ size ] ]
];

agentsIconPreview // endDefinition;


(* Save reads the fields of the window it is in *)
agentsSaveButton // beginDefinition;

agentsSaveButton[ ] := Replace[
    acpActionCode[ "AgentsWindow", "Save", EvaluationNotebook[ ] ],
    Hold[ code_ ] :> Button[
        sessionsButtonLabel[ acpLabel[ "AgentsWindowFormSave" ], "Primary" ],
        code,
        Appearance -> "Suppressed",
        BoxID      -> "ACPAgentsFormSave",
        Method     -> "Preemptive"
    ]
];

agentsSaveButton // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*View Parts*)
agentsButton // beginDefinition;

(* ImageSize -> All: a button alone in a panel's row would otherwise fill the row (a button in a grid fills its item) *)
agentsButton[ label_String, style_String, { action_String, args___ }, boxID_String ] :=
    acpActionButton[ sessionsButtonLabel[ label, style ], { "AgentsWindow", action, args }, BoxID -> boxID, ImageSize -> All ];

agentsButton // endDefinition;


(* A text button in the accent color *)
agentsLink // beginDefinition;

agentsLink[ label_String, { action_String, args___ }, boxID_String ] := acpActionButton[
    Mouseover[
        Style[ label, FontSize -> 12, FontColor -> $sessionsAccent ],
        Style[ label, FontSize -> 12, FontColor -> $sessionsAccent, FontVariations -> { "Underline" -> True } ]
    ],
    { "AgentsWindow", action, args },
    BaseStyle -> $agentsTextStyle,
    BoxID     -> boxID,
    ImageSize -> All (* as agentsButton *)
];

agentsLink // endDefinition;


agentsButtonRow // beginDefinition;
agentsButtonRow[ buttons_List ] := Row[ buttons, Spacer[ 6 ] ];
agentsButtonRow // endDefinition;


(* A panel's content, on the panel's background below a divider *)
agentsPanelColumn // beginDefinition;

(* No ItemSize -> Full in the column: its strings would not wrap *)
agentsPanelColumn[ items_List ] := Framed[
    Column[ Flatten @ items, Alignment -> Left, Spacings -> 0.7 ],
    Background     -> $agentsPanelBackground,
    FrameMargins   -> { { 10, 10 }, { 9, 9 } },
    FrameStyle     -> $agentsCardFrame,
    ImageSize      -> Full,
    RoundingRadius -> 4
];

agentsPanelColumn // endDefinition;


agentsPanelText // beginDefinition;
agentsPanelText[ text_String ] := agentsPanelText[ text, $sessionsFont ];
agentsPanelText[ text_String, color_ ] := agentsWrappedText[ text, color ];
agentsPanelText[ _, ___ ] := Nothing;
agentsPanelText // endDefinition;


(* A paragraph that wraps like text: an inline text cell uses the whole width and starts every line at the left edge (a
   string in a grid would be broken into balanced lines, with the space at the start of the next line). The text is
   neutralized: linear syntax in a text cell's string would be interpreted. *)
agentsWrappedText // beginDefinition;
agentsWrappedText[ text_String, color_ ] := RawBoxes @ Cell[ agentsText @ text, FontSize -> 12, FontColor -> color ];
agentsWrappedText // endDefinition;


agentsErrorBox // beginDefinition;

agentsErrorBox[ text_String ] := Framed[
    agentsWrappedText[ text, acpColor[ "ErrorFont" ] ],
    Background     -> acpColor[ "ErrorBackground" ],
    FrameMargins   -> { { 8, 8 }, { 5, 5 } },
    FrameStyle     -> acpColor[ "ErrorFrame" ],
    ImageSize      -> Full,
    RoundingRadius -> 4
];

agentsErrorBox[ _ ] := Nothing;

agentsErrorBox // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
