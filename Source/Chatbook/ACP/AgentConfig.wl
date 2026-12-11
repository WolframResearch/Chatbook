(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`AgentConfig`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"            ];
Needs[ "Wolfram`Chatbook`Common`"     ];
Needs[ "Wolfram`Chatbook`ACP`Common`" ];

(* The agents of the ACP window (see docs/acp-window.md, "Agents"): the built-in definitions of Agents.wl's $acpAgents
   with the user's configuration on this computer applied (a command line or environment of their own for a built-in
   agent, and custom agents), the configuration file, the status of each agent for menus, display names, and the
   parsing of the command line and environment fields of the Agents window's form.

   The configuration file holds data only: it is parsed without evaluation, and a file with anything but lists,
   associations, rules, strings, numbers, True, False, None and Automatic counts as empty. Environment values are
   stored in plain text (the ACP window is a prototype). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)

(* The built-in agents, in menu order (tests add more definitions to $acpAgents, which are not listed) *)
$acpBuiltInAgents = { "OpenCode", "Antigravity", "Claude", "Codex" };

(* The agent of a window record without one, and of new windows when the last agent is not known *)
$acpDefaultAgent = "OpenCode";

(* The configuration file: Automatic is FileNameJoin[{ChatbookFilesDirectory["ACP"], "Agents.wl"}]; tests set a file *)
If[ ! StringQ @ $acpAgentsFile, $acpAgentsFile = Automatic ];

$configVersion   = 1;
$customIDPattern = "Custom-" ~~ Repeated[ HexadecimalCharacter, { 12 } ];
$maxNameLength   = 80;
$maxIconLength   = 200000; (* base64 characters of a custom icon (a 64x64 PNG is far smaller) *)
$controlCharacter = RegularExpression[ "[\\x00-\\x1f\\x7f]" ];
$environmentName  = RegularExpression[ "[A-Za-z_][A-Za-z0-9_]*" ];

(* The symbols that the configuration file may contain *)
$dataSymbols = HoldComplete /@ Unevaluated @ { HoldComplete, List, Association, Rule, True, False, None, Automatic };

(* Session state: the configuration as read (<| "File" -> file, "Agents" -> entries |>), the status of each agent, and
   the change counter of acpAgentsSymbol *)
If[ ! MatchQ[ $configCache, _Association | None ], $configCache = None ];
If[ ! AssociationQ @ $statusCache, $statusCache = <| |> ];
If[ ! IntegerQ @ $acpAgentsChange, $acpAgentsChange = 0 ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Agents*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentIDs*)

(* The built-in agents in menu order, then the custom agents by name *)
acpAgentIDs // beginDefinition;

acpAgentIDs[ ] := Join[
    Select[ $acpBuiltInAgents, KeyExistsQ[ $acpAgents, # ] & ],
    SortBy[ Select[ Keys @ agentsConfig[ ], acpCustomAgentQ ], { ToLowerCase @ acpAgentDisplayName @ #, # } & ]
];

acpAgentIDs // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentDefinition*)

(* The effective definition of an agent (the keys of Agents.wl's $acpAgents): a built-in one with the command line
   and environment that the user configured on this computer, or a custom agent's registration as a definition; else
   Failure["UnknownAgent", ...]. The configuration belongs to this computer: a remote window uses the built-in
   definition as it is (Agents.wl's acpAgentSpec). *)
acpAgentDefinition // beginDefinition;

acpAgentDefinition[ id_String ] := Module[ { entry, base },
    entry = acpAgentConfigEntry @ id;
    base  = Lookup[ $acpAgents, id, None ];
    Which[
        acpCustomAgentQ @ id && AssociationQ @ entry, customDefinition @ entry,
        AssociationQ @ base, applyOverride[ base, entry ],
        True, unknownAgent @ id
    ]
];

acpAgentDefinition[ id_ ] := unknownAgent @ ToString @ id;

acpAgentDefinition // endDefinition;


(* A configured "Command" replaces the program and its arguments (and the install URL: the errors of a configured
   program name it, see Agents.wl's programCommand); a configured "Environment" is added to the agent's own environment
   (the inherited one if it has none), which is only evaluated when the agent starts. *)
applyOverride // beginDefinition;

applyOverride[ base_Association, entry_Association ] := Module[ { def = base, env },
    Replace[
        Lookup[ entry, "Command", None ],
        { program_String, args___String } :> (def = <| def, "Executable" -> program, "Arguments" -> { args }, "InstallURL" -> None |>)
    ];
    env = Lookup[ entry, "Environment", <| |> ];
    If[ AssociationQ @ env && env =!= <| |>,
        With[ { b = base, e = env }, def = <| def, "Environment" :> Join[ agentEnvironment @ b, e ] |> ]
    ];
    def
];

applyOverride[ base_Association, _ ] := base;

applyOverride // endDefinition;


agentEnvironment // beginDefinition;
agentEnvironment[ agent_Association ] := Replace[ Lookup[ agent, "Environment", Inherited ], Except[ _Association ] :> acpInheritedEnvironment[ ] ];
agentEnvironment // endDefinition;


(* A custom agent: its program and arguments, its variables added to the inherited environment (a local agent) or
   exported by the launch script (a remote one, Agents.wl's remoteAgentSpec); no install URL, so that its errors name
   the program instead *)
customDefinition // beginDefinition;

customDefinition[ entry_Association ] := With[ { env = Lookup[ entry, "Environment", <| |> ] },
    <|
        "Name"        -> StringTrim @ entry[ "Name" ],
        "Executable"  -> First @ entry[ "Command" ],
        "Arguments"   -> Rest @ entry[ "Command" ],
        "Environment" :> If[ env === <| |>, Inherited, Join[ acpInheritedEnvironment[ ], env ] ],
        "Variables"   -> env,
        "InstallURL"  -> None
    |>
];

customDefinition // endDefinition;


unknownAgent // beginDefinition;

unknownAgent[ id_String ] := Failure[ "UnknownAgent", <|
    "MessageTemplate"   -> acpConnectionLabel[ "ErrorUnknownAgent", <| "agent" -> id |> ],
    "MessageParameters" -> { },
    "Agent"             -> id
|> ];

unknownAgent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentProperty*)

(* A key of an agent's definition ("SignInCommand", "AlwaysScopeHint", "InstallURL", "Icon", ...), or None *)
acpAgentProperty // beginDefinition;

acpAgentProperty[ id_, key_String ] := Replace[ acpAgentDefinition @ id, { def_Association :> Lookup[ def, key, None ], _ -> None } ];

acpAgentProperty // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentDisplayName*)

(* The name of an agent everywhere in the window (not the title it gives itself in initialize); the ID if unknown *)
acpAgentDisplayName // beginDefinition;

acpAgentDisplayName[ id_String ] := Replace[ acpAgentProperty[ id, "Name" ], Except[ _String? (StringLength[ # ] > 0 &) ] -> id ];

acpAgentDisplayName // endDefinition;


(* The agent's name for a window record: the name stored when it connected (Connection.wl), or its configured name *)
acpWindowAgentName // beginDefinition;

acpWindowAgentName[ window_Association ] := Replace[
    Lookup[ Replace[ Lookup[ window, "AgentInfo", None ], Except[ _Association ] -> <| |> ], "Name", None ],
    Except[ _String? (StringLength[ # ] > 0 &) ] :> acpAgentDisplayName @ Replace[ Lookup[ window, "Agent", None ], Except[ _String ] -> $acpDefaultAgent ]
];

acpWindowAgentName[ _ ] := acpAgentDisplayName @ $acpDefaultAgent;

acpWindowAgentName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentRemoteSSH*)

(* The SSH settings (canonical) of a remote custom agent; None for built-in agents and local custom agents *)
acpAgentRemoteSSH // beginDefinition;

acpAgentRemoteSSH[ id_String ] /; acpCustomAgentQ @ id := Replace[
    Lookup[ Replace[ acpAgentConfigEntry @ id, Except[ _Association ] -> <| |> ], "Remote", None ],
    Except[ _Association ] -> None
];

acpAgentRemoteSSH[ _ ] := None;

acpAgentRemoteSSH // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpNewCustomAgentID*)
acpNewCustomAgentID // beginDefinition;
acpNewCustomAgentID[ ] := "Custom-" <> StringTake[ StringDelete[ CreateUUID[ ], "-" ], 12 ];
acpNewCustomAgentID // endDefinition;


(* Whether an agent ID is a custom agent's (also used by Connection.wl: the advice of a custom agent's timeout) *)
acpCustomAgentQ // beginDefinition;
acpCustomAgentQ[ id_String ] := StringMatchQ[ id, $customIDPattern ];
acpCustomAgentQ[ _ ] := False;
acpCustomAgentQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Status*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentStatus*)

(* <| "State" -> "Ready" | "NotSetUp" | "Remote", "Path" -> the program or None, "Detail" |> for menus and the Agents
   window: a built-in agent is "Ready" when its configured program exists ("Detail" -> "Configured") or its program
   is found on this computer ("Detected"), else "NotSetUp" ("Missing"); a local custom agent when its program exists
   ("Configured"); a remote custom agent is always "Remote" ("Path": its program on the host, not checked). Only file
   checks, cached for the session: every write of the configuration clears the cache, and acpRefreshAgentStatus[]
   checks the cached agents again. *)
acpAgentStatus // beginDefinition;

acpAgentStatus[ id_String ] := Lookup[ $statusCache, id, $statusCache[ id ] = agentStatus @ id ];

acpAgentStatus // endDefinition;


agentStatus // beginDefinition;

agentStatus[ id_String ] := Module[ { entry, def, program },
    entry = Replace[ acpAgentConfigEntry @ id, Except[ _Association ] -> <| |> ];
    If[ AssociationQ @ acpAgentRemoteSSH @ id,
        Return[ <| "State" -> "Remote", "Path" -> First @ entry[ "Command" ], "Detail" -> "Remote" |>, Module ]
    ];
    def = acpAgentDefinition @ id;
    If[ FailureQ @ def, Return[ <| "State" -> "NotSetUp", "Path" -> None, "Detail" -> "Unknown" |>, Module ] ];
    program = acpAgentProgram @ def;
    <|
        "State"  -> If[ StringQ @ program, "Ready", "NotSetUp" ],
        "Path"   -> program,
        "Detail" -> Which[ ! StringQ @ program, "Missing", KeyExistsQ[ entry, "Command" ], "Configured", True, "Detected" ]
    |>
];

agentStatus // endDefinition;


(* The Agents window's checks (when it opens, and "Check again"). A state that changed (e.g. a program installed
   outside Chatbook) is a change of the agents (acpAgentsChanged), so that open toolbars rebuild their agent menus. The
   statuses of a configuration that is no longer cached ($configCache None, e.g. after the tests' resets) are only
   dropped. *)
acpRefreshAgentStatus // beginDefinition;

acpRefreshAgentStatus[ ] := Module[ { old = $statusCache },
    $statusCache = <| |>;
    If[ AssociationQ @ $configCache && AnyTrue[ Keys @ old, acpAgentStatus[ # ][ "State" ] =!= old[ # ][ "State" ] & ],
        acpAgentsChanged[ ]
    ];
    Null
];

acpRefreshAgentStatus // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentsChanged*)

(* The change symbol of the agents (as HoldComplete[ sym ], for acpTrackedDynamic): views that list agents or their
   status track it. acpAgentsChanged[] bumps it: after every write of the configuration, after a setup, and when a
   check finds a changed status (acpRefreshAgentStatus). *)
acpAgentsSymbol // beginDefinition;
acpAgentsSymbol[ ] := HoldComplete @ $acpAgentsChange;
acpAgentsSymbol // endDefinition;

acpAgentsChanged // beginDefinition;
acpAgentsChanged[ ] := ($acpAgentsChange = Mod[ $acpAgentsChange + 1, 2^30 ]; Null);
acpAgentsChanged // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration File*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpAgentConfigEntry*)

(* The configuration of an agent: a built-in agent's override (<| "Command", "Environment" |>, either or both), a custom
   agent's registration (<| "Name", "Icon", "Remote", "Command", "Environment" |>), or None *)
acpAgentConfigEntry // beginDefinition;
acpAgentConfigEntry[ id_String ] := Lookup[ agentsConfig[ ], id, None ];
acpAgentConfigEntry[ _ ] := None;
acpAgentConfigEntry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpSetAgentConfigEntry*)

(* Stores an agent's entry (it must be valid: acpValidAgentEntryQ), or gives a Failure *)
acpSetAgentConfigEntry // beginDefinition;

acpSetAgentConfigEntry[ id_String, entry_Association ] := Module[ { written },
    If[ ! acpValidAgentEntryQ[ id, entry ], Return[ Failure[ "InvalidAgentEntry", <| "Agent" -> id |> ], Module ] ];
    written = writeConfig @ Append[ agentsConfig[ ], id -> entry ];
    If[ FailureQ @ written, written, entry ]
];

acpSetAgentConfigEntry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpRemoveAgentConfigEntry*)

(* A built-in agent goes back to its own command line; a custom agent is removed *)
acpRemoveAgentConfigEntry // beginDefinition;

acpRemoveAgentConfigEntry[ id_String ] := With[ { agents = agentsConfig[ ] },
    If[ KeyExistsQ[ agents, id ], writeConfig @ KeyDrop[ agents, id ], Null ]
];

acpRemoveAgentConfigEntry // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpValidAgentEntryQ*)

(* Whether an entry can be stored for the ID: a built-in agent's override has only "Command" and "Environment" (at least
   one); a custom agent ("Custom-" and 12 hexadecimal digits) has a name (one line, at most $maxNameLength characters)
   and a command, and optionally an icon (<| "PNG" -> base64 |>), SSH settings in their canonical form and an
   environment. A command is { program, args... } with a program; environment variables have shell names and one-line
   values. *)
acpValidAgentEntryQ // beginDefinition;

acpValidAgentEntryQ[ id_String, entry_Association ] := Which[
    acpCustomAgentQ @ id,
        And[
            SubsetQ[ { "Name", "Icon", "Remote", "Command", "Environment" }, Keys @ entry ],
            agentNameQ @ Lookup[ entry, "Name", None ],
            commandQ @ Lookup[ entry, "Command", None ],
            iconQ @ Lookup[ entry, "Icon", None ],
            remoteQ @ Lookup[ entry, "Remote", None ],
            environmentQ @ Lookup[ entry, "Environment", <| |> ]
        ],
    KeyExistsQ[ $acpAgents, id ],
        And[
            entry =!= <| |>,
            SubsetQ[ { "Command", "Environment" }, Keys @ entry ],
            ! KeyExistsQ[ entry, "Command" ] || commandQ @ entry[ "Command" ],
            environmentQ @ Lookup[ entry, "Environment", <| |> ]
        ],
    True,
        False
];

acpValidAgentEntryQ[ _, _ ] := False;

acpValidAgentEntryQ // endDefinition;


agentNameQ[ name_String ] := 0 < StringLength @ StringTrim @ name <= $maxNameLength && ! StringContainsQ[ name, $controlCharacter ];
agentNameQ[ _ ] := False;

commandQ[ { program_String, ___String } ] := StringTrim @ program =!= "" && ! StringContainsQ[ program, $controlCharacter ];
commandQ[ _ ] := False;

iconQ[ None ] := True;
iconQ[ KeyValuePattern[ "PNG" -> png_String ] ] := StringLength @ png <= $maxIconLength && StringMatchQ[ png, RegularExpression[ "[A-Za-z0-9+/=]*" ] ];
iconQ[ _ ] := False;

remoteQ[ None ] := True;
remoteQ[ ssh_Association ] := acpSSHSettings @ ssh === ssh;
remoteQ[ _ ] := False;

environmentQ[ env_Association ] := AllTrue[ Normal @ env, environmentRuleQ ];
environmentQ[ _ ] := False;

environmentRuleQ[ name_String -> value_String ] := StringMatchQ[ name, $environmentName ] && ! StringContainsQ[ value, "\n" | "\r" | FromCharacterCode[ 0 ] ];
environmentRuleQ[ _ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Reading*)

(* The valid entries of the configuration file (invalid ones are dropped), cached for the file *)
agentsConfig // beginDefinition;

agentsConfig[ ] := With[ { file = agentsFile[ "Read" ] },
    If[ AssociationQ @ $configCache && $configCache[ "File" ] === file,
        $configCache[ "Agents" ],
        Last[ $configCache = <| "File" -> file, "Agents" -> readConfig @ file |> ]
    ]
];

agentsConfig // endDefinition;


(* mode "Write" creates the folder *)
agentsFile // beginDefinition;

agentsFile[ mode: "Read" | "Write" ] := Replace[
    $acpAgentsFile,
    Except[ _String ] :> FileNameJoin @ { ChatbookFilesDirectory[ "ACP", "EnsureDirectory" -> mode === "Write" ], "Agents.wl" }
];

agentsFile // endDefinition;


readConfig // beginDefinition;

readConfig[ file_String ] := Module[ { data, agents },
    data   = If[ TrueQ @ Quiet @ FileExistsQ @ file, parseData @ Quiet @ ReadString @ file, None ];
    agents = If[ MatchQ[ data, KeyValuePattern[ "Version" -> $configVersion ] ], Lookup[ data, "Agents", <| |> ], <| |> ];
    If[ AssociationQ @ agents, Association @ KeyValueMap[ If[ acpValidAgentEntryQ[ #1, #2 ], #1 -> #2, Nothing ] &, agents ], <| |> ]
];

readConfig // endDefinition;


(* The expression in a string, if it is data only (see $dataSymbols); parsed without evaluation (new symbols go into a
   context of their own, and are not evaluated) *)
parseData // beginDefinition;

parseData[ text_String ] := Module[ { held, symbols },
    held = Block[ { $Context = "Wolfram`Chatbook`ACP`AgentConfig`Data`", $ContextPath = { "System`" } },
        Quiet @ ToExpression[ text, InputForm, HoldComplete ]
    ];
    (* each line is an expression: the header comment's is Null *)
    held = Replace[ held, h_HoldComplete :> DeleteCases[ h, Null ] ];
    If[ ! MatchQ[ held, HoldComplete[ _ ] ], Return[ None, Module ] ];
    symbols = DeleteDuplicates @ Cases[ held, s_Symbol :> HoldComplete @ s, { 0, Infinity }, Heads -> True ];
    If[ SubsetQ[ $dataSymbols, symbols ], ReleaseHold @ held, None ]
];

parseData[ _ ] := None;

parseData // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Writing*)

(* Writes the entries atomically (a temporary file in the same folder, renamed over the file), then updates the cache,
   clears the status cache, drops the decoded icons of removed agents (AgentIcons.wl) and bumps the change symbol.
   Gives Null or Failure["AgentsFileNotWritten", ...]. *)
writeConfig // beginDefinition;

writeConfig[ agents_Association ] := Module[ { file, tmp, text, written },
    file = agentsFile[ "Write" ];
    tmp  = file <> ".tmp-" <> CreateUUID[ ];
    text = StringJoin[
        "(* The agents of Chatbook's ACP window on this computer. Written by Chatbook, read as data only. *)\n",
        ToString[ <| "Version" -> $configVersion, "Agents" -> agents |>, InputForm, CharacterEncoding -> "ASCII" ],
        "\n"
    ];
    written = Quiet @ Catch[
        WriteString[ tmp, text ];
        Close @ tmp;
        RenameFile[ tmp, file, OverwriteTarget -> True ],
        _,
        $Failed &
    ];
    If[ ! StringQ @ written,
        Quiet @ DeleteFile @ tmp;
        Return[ Failure[ "AgentsFileNotWritten", <| "File" -> file |> ], Module ]
    ];
    $configCache = <| "File" -> agentsFile[ "Read" ], "Agents" -> agents |>;
    $statusCache = <| |>;
    acpPruneAgentIcons @ Keys @ agents;
    acpAgentsChanged[ ]
];

writeConfig // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Form Fields*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpParseArguments*)

(* One line of arguments: words separated by spaces, where double quotes enclose spaces (and are not part of the word:
   --name="a b" is --name=a b, "" an empty argument). There are no escapes, so an argument can't contain a double quote.
   Gives the list of arguments or a Failure with a message for the form. *)
acpParseArguments // beginDefinition;

acpParseArguments[ text_String ] :=
    If[ OddQ @ StringCount[ text, "\"" ],
        fieldFailure[ "AgentArgumentsQuote", <| |> ],
        StringDelete[ #, "\"" ] & /@ StringCases[ text, $argumentWord ]
    ];

acpParseArguments // endDefinition;

$argumentWord = (("\"" ~~ Except[ "\"" ]... ~~ "\"") | Except[ WhitespaceCharacter | "\"" ])..;


acpFormatArguments // beginDefinition;

acpFormatArguments[ args: { ___String } ] := StringRiffle[
    If[ # === "" || StringContainsQ[ #, WhitespaceCharacter ], "\"" <> # <> "\"", # ] & /@ args,
    " "
];

acpFormatArguments // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpParseEnvironment*)

(* NAME=value lines (blank lines are ignored; a later line for the same name wins). Gives an association or a Failure
   with a message for the form (the line number, never the value). *)
acpParseEnvironment // beginDefinition;

acpParseEnvironment[ text_String ] := Module[ { lines, bad },
    lines = Select[ MapIndexed[ { StringTrim[ #1, "\r" ], First @ #2 } &, StringSplit[ text, "\n", All ] ], StringTrim @ First @ # =!= "" & ];
    bad   = SelectFirst[ lines, ! StringMatchQ[ First @ #, $environmentLine ] &, None ];
    If[ ListQ @ bad, Return[ fieldFailure[ "AgentEnvironmentLine", <| "n" -> Last @ bad |> ], Module ] ];
    (* the value is everything after the first "=", also nothing *)
    Association @ Flatten @ StringCases[ First /@ lines, $environmentLine :> ("$1" -> "$2") ]
];

acpParseEnvironment // endDefinition;

$environmentLine = RegularExpression[ "\\s*([A-Za-z_][A-Za-z0-9_]*)=(.*)" ];


acpFormatEnvironment // beginDefinition;
acpFormatEnvironment[ env_Association ] := StringRiffle[ KeyValueMap[ #1 <> "=" <> #2 &, env ], "\n" ];
acpFormatEnvironment // endDefinition;


fieldFailure // beginDefinition;

fieldFailure[ key_String, params_Association ] := Failure[ key, <|
    "MessageTemplate"   -> acpLabel[ key, params ],
    "MessageParameters" -> { }
|> ];

fieldFailure // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
