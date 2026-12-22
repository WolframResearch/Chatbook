(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`ACP`MCP`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"                  ];
Needs[ "Wolfram`Chatbook`Common`"           ];
Needs[ "Wolfram`Chatbook`ChatModes`Common`" ];
Needs[ "Wolfram`Chatbook`ACP`Common`"       ];

(* The MCP server of the notebook tools (see docs/acp-window.md, "MCP server"): one Streamable HTTP MCP server per
   kernel (AgentTools' StartMCPSocketServer, on 127.0.0.1) with the Notebook Assistant's tools (see "Tools": the
   notebook tools of Tools/NotebookTools.wl, the evaluator in the user's kernel session, documentation, Wolfram|Alpha,
   ...), which a local window offers to its agent in session/new, session/load and session/resume (acpMCPServersParam),
   with a bearer token of its connection.

   Rules:
   * AgentTools is optional. It is loaded on demand the first time a local window that offers the server connects
     (acpMCPEnsureServer, called by acpConnect in the pump), never when Chatbook loads, and only a version that declares
     StartMCPSocketServer is loaded. Its symbols are only referenced through agentTools["name"] once it is loaded, so
     neither this kernel nor the MX file gets them otherwise. Without such an AgentTools the sessions get no MCP servers
     ("MCPServerUnavailable", logged once).
   * A window offers the server (acpMCPEnabledQ) with "ACPMCPServer" -> True, or with Automatic for every agent but
     OpenCode, and for OpenCode when Chatbook starts its own program, which gets OPENCODE_CONFIG_CONTENT and so its
     "ask" rule for the evaluator ($acpMCPAskTools); a command line that runs another program (docker, env, ssh, a
     wrapper) may not pass that on. The other agents gate the evaluator with their own permission modes.
   * Tokens: every connection of such a window gets a random 256-bit token (acpMCPConnectionStarted, right after acpConnect
     claimed the connection, before "initialize" is sent). A token is valid while its window's "Connection" is still that
     connection and the window still offers the server, so every way a connection ends (failConnection, onAgentExited,
     acpDisconnect, acpForgetWindow), and turning the setting off, revokes it, and housekeeping forgets revoked ones.
     Tokens are secrets: they are kept in $mcpTokens, in the parameters of the session requests, and in AgentTools'
     response and Reject functions of the queued calls ($mcpResponders, see queueCall) only, never in the window record,
     the TaggingRules, the queue, the debug log, a Failure or a message.
   * The server's handler runs inside SocketListen, a preemptive evaluation (R2): the authentication function
     (acpMCPAuthorizedQ) is a lookup, and the evaluation function (acpMCPEnqueue) only queues the call and schedules
     acpMCPKick. Neither makes front end calls or waits.
   * In a notebook front end's kernel, tool calls run on the kernel's main link: acpMCPKick (in the pump) fires the
     Method -> "Queued" button of a hidden notebook (the technique of Developer/FrontEndServer), whose ButtonFunction,
     acpMCPDrain, runs the queued calls one after the other as a main link evaluation: it evaluates each call's
     "EvaluationExpression" and gives the value to AgentTools' "ResponseFunction", which writes the answer. Meanwhile the
     front end's Dynamics and the pump keep running, calls wait behind the user's own evaluations, and Alt+. aborts the
     running call (answered "aborted"). The front end merges the triggers of a button and drops its pending run
     when the evaluation ahead of it is aborted, so the button drains the whole queue, and housekeeping triggers it again
     when calls wait with no drain running.
   * Without a notebook front end (tests; also under UsingFrontEnd, whose pump tasks see $FrontEnd === Null), and when the
     button can't be used (no window's kernel is known, or it can't be fired), the pump drains the queue itself.
   * Other ACP work that makes front end calls and can take seconds runs on the main link the same way: acpMainLinkRun
     queues it as a job ($mcpJobs), which the drain runs in turn with the tool calls, in the order they were queued
     (Attachments.wl's preparation of the attachments of a message: notebooks converted to markdown, graphics
     rasterized; showing the edits of the tools).
   * A call runs with the state that the tools read, as in a Notebook Assistant chat (withToolState): the chat settings
     and tools resolved when the server started, and the chat of the calling window (its ConversationUUID), for which
     the notebook tools keep their snapshots. The user sees the edits of a call to an open notebook as a diff right
     after it (showToolCallEdits), and the other edits (new notebooks, files, and all of them where the front end makes
     no snapshots) when the window's turn ends, its chat is cleared, or its connection ends (acpMCPShowEdits:
     showChatEdits).
   * The server runs only while it is used: housekeeping stops it once no connection has had a valid token for
     $mcpIdleStopDelay seconds (the next connect starts it again), and for the rest of the kernel session once the kernel
     holds too many file descriptors (the 15.0.1 kernel leaks some for every connection SocketListen accepts, with or
     without a token). *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Configuration*)
(* Not "Wolfram": OpenCode registers MCP servers by name, and this one would replace the user's own Wolfram MCP server
   (AgentTools adds every server under that name), whose other tools the agent keeps (Agents.wl's
   $conflictingWolframMCPTools) *)
$acpMCPServerName     = "WolframFrontend";
$mcpPath              = "/mcp";
$mcpRetriggerDelay    = 3;  (* seconds since the last trigger after which waiting calls trigger the drain again *)
$mcpHousekeepingTicks = 5;  (* publication ticks (0.2 s each) between housekeeping runs *)
$mcpIdleStopDelay     = 30; (* seconds without a valid token after which housekeeping stops the server *)
$mcpFdCheckInterval   = 5;  (* seconds between the checks of the kernel's file descriptors while the server runs *)
$mcpFdStopFraction    = 0.75; (* the share of fileDescriptorLimit[] at which the server is stopped for good *)
(* select()'s FD_SETSIZE: a kernel with more file descriptors breaks SocketListen (in a front end's kernel the listener
   stopped answering; a wolframscript kernel crashed at 1064), whatever the soft limit of open files (524288 there) *)
$mcpFdSetSize         = 1024;
$mcpPumpTag           = "ACPMCPPump"; (* the button's BoxID, its cell's tag and the pump notebook's TaggingRules key *)
$mcpAgentToolsContext = "Wolfram`AgentTools`";
$mcpServerFunction    = "Wolfram`AgentTools`StartMCPSocketServer";

(* Machine names (the LLMTools' "Name") of the tools the server offers that change notebooks the user has open, and of
   the tools OpenCode asks the user about before it calls them (acpMCPToolPermissions). The edit tools don't ask: the
   user accepts or rejects their edits afterwards, or has them applied without asking ("AutoApplyNotebookEdits"), as in
   a Notebook Assistant chat. That includes code that their "evaluate" runs, which runs before the user accepts the
   edit; the evaluator asks. *)
$acpNotebookEditTools = { "edit_in_cell", "write_cells" };
$acpMCPAskTools       = { "wolfram_language_evaluator" };

(* Machine names of the tools that make a notebook of the agent's markdown with the chat formatter (CreateNotebook's
   FormatChatOutput): they run with it as untrusted content (withUntrustedContent), as the window formats the agent's
   answers (Rendering.wl). The other notebook tools read the agent's text with the cell syntax, which needs HTML
   entities read. *)
$mcpUntrustedTextTools = { "create_notebook" };

(* Canonical names (the keys of $selectedTools) of the Notebook Assistant's tools that the server leaves out
   (resolveToolState): WebFetcher, since OpenCode has its own webfetch tool (without it, web_searcher's results don't
   ask for web_fetcher either: toolSelectedQ), and ActivateSkill, since the agent doesn't get the list of skills that
   its description points to (the skills catalog of the system prompt; the plan is to offer the skills over MCP once
   AgentTools supports that). FileReader is kept for its Import-based reading
   of files (PDF pages, images, data and other formats). *)
$mcpLeftOutTools = { "ActivateSkill", "WebFetcher" };

$mcpEndedText  = "The ACP connection that made this call has ended.";
$mcpFailedText = "The tool call failed because of an internal error in Chatbook.";

(* The server's initialize "instructions" (mcpInstructions): OpenCode gives them to the model with the server's tools.
   The parts about the notebook tools and the evaluator are left out without them; the cell syntax prompt of the
   Notebook Assistant follows. *)
$mcpInstructions = "\
These are the Notebook Assistant's tools of the user's Wolfram desktop app (the front end). Their descriptions and \
results name tools in CamelCase: ReadCells is read_cells, WriteCells is write_cells, and so on.";

$mcpNotebookInstructions = "\
* You are not shown the user's notebooks: start with list_notebooks, or read_cells, which reads the notebook the user \
is working in unless you give another one. read_cells with cells \"selection\" gives the cells around the user's \
selection.
* The notebooks are open in the front end, unsaved changes included; they are not files in your workspace.";

$mcpShownEditsInstructions = "\
* Edits go to a hidden snapshot of a notebook, which the user sees as a diff to accept or reject: in an open notebook \
right after each call, for a new notebook or a .nb file at the end of your turn.";

(* Where the front end makes no snapshots (Tools/StagedNotebookEdits.wl): *)
$mcpStagedEditsInstructions = "\
* Edits of an open notebook go to a hidden copy of it: the notebook does not change during your turn, and the user \
applies or discards your edits when it has ended. A new notebook is shown at the end of your turn. A .nb file that is \
not open can only be read.";

$mcpEvaluatorInstructions = "\
* wolfram_language_evaluator evaluates code in the user's kernel session.";

$mcpWaitInstructions = "\
* A call waits while the user's own evaluation runs in the front end.";

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*State*)

(* Not reset if this file is reloaded during development, so that a running server, its tokens and the queued calls are
   kept. In the MX build they start out empty.
     $mcpServer          None, or <| "Object" -> the MCPSocketServerObject, "URL", "Port", "StartedAt", "ToolState" |>
                         ("ToolState": see resolveToolState)
     $mcpTokens          token -> <| "Window" -> nbo, "Connection" -> conn, "IssuedAt" -> time |>
     $mcpQueue           the queued calls, oldest first: <| "ID", "Info" -> info without its "Token" (and stand-ins for its
                         "ResponseFunction" and "Reject", see queueCall), "Caller" -> <| "Window", "Connection" |> of the
                         token (or None), "QueuedAt" -> time |>
     $mcpResponders      ID -> <| "ResponseFunction", "Reject" |> of a queued call, as AgentTools gave them (they hold its
                         bearer token)
     $mcpJobs            the other main link jobs (acpMainLinkRun), oldest first: <| "ID", "Eval" -> HoldComplete[ eval ],
                         "Label", "QueuedAt" -> time |>
     $mcpEvaluator       None, or the Evaluator of the ACP windows (this kernel), read when a token is issued in a
                         notebook front end's kernel: the kernel of the pump button
     $mcpIdleSince       None, or the time since which the server has run without a valid token
     $mcpFdLimitReached  True once the server was stopped because the kernel held too many file descriptors
     $mcpWindowChats     window -> the chats (ConversationUUIDs) that its tool calls ran for and whose edits have not
                         been shown at the end of a turn yet (acpMCPShowEdits)
     $documentationState the warm-up of the documentation catalogs (see "Documentation Context"): None (not run yet, or
                         aborted), "WarmingUp", True (ready), or False (the vector databases or the snippet descriptions
                         are not installed: no catalogs in this kernel session) *)
If[ ! MatchQ[ $mcpServer, _Association | None ], $mcpServer = None ];
If[ ! AssociationQ @ $mcpTokens, $mcpTokens = <| |> ];
If[ ! ListQ @ $mcpQueue, $mcpQueue = { } ];
If[ ! AssociationQ @ $mcpResponders, $mcpResponders = <| |> ];
If[ ! ListQ @ $mcpJobs, $mcpJobs = { } ];
If[ ! IntegerQ @ $mcpJobCount, $mcpJobCount = 0 ];
If[ ! BooleanQ @ $mcpDraining, $mcpDraining = False ];
If[ ! NumberQ @ $mcpLastKick, $mcpLastKick = 0 ];
If[ ! MatchQ[ $mcpPumpNotebook, _NotebookObject ], $mcpPumpNotebook = None ];
If[ ! MatchQ[ $mcpPumpBox, _BoxObject ], $mcpPumpBox = None ];
If[ ! BooleanQ @ $mcpUnavailableLogged, $mcpUnavailableLogged = False ];
If[ ! StringQ @ $mcpEvaluator, $mcpEvaluator = None ];
If[ ! NumberQ @ $mcpIdleSince, $mcpIdleSince = None ];
If[ ! NumberQ @ $mcpLastFdCheck, $mcpLastFdCheck = 0 ];
If[ ! BooleanQ @ $mcpFdLimitReached, $mcpFdLimitReached = False ];
If[ ! AssociationQ @ $mcpWindowChats, $mcpWindowChats = <| |> ];
If[ ! MatchQ[ $documentationState, None | "WarmingUp" | True | False ], $documentationState = None ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*AgentTools*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPAvailableQ*)

(* Whether an AgentTools with StartMCPSocketServer is loaded (it is loaded if needed and possible). Never throws. *)
acpMCPAvailableQ // beginDefinition;
acpMCPAvailableQ[ ] := TrueQ @ loadAgentTools[ ];
acpMCPAvailableQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*loadAgentTools*)

(* True or a Failure ("AgentToolsMissing", "AgentToolsTooOld"). A loaded AgentTools that is too old is only replaced by
   the one of AGENTTOOLS_DIRECTORY (see loadAgentTools0), so that result is kept until that variable changes; a missing
   one is looked for again at the next connect. *)
If[ ! MatchQ[ $agentToolsLoaded, True | _Failure ], $agentToolsLoaded = None ];

loadAgentTools // beginDefinition;
loadAgentTools[ ] := If[ loadAgainQ @ $agentToolsLoaded, loadAgentTools0[ ], $agentToolsLoaded ];
loadAgentTools // endDefinition;


loadAgainQ // beginDefinition;
loadAgainQ[ None ] := True;
loadAgainQ[ Failure[ "AgentToolsTooOld", KeyValuePattern[ "Directory" -> dir_ ] ] ] := dir =!= agentToolsDirectory[ ];
loadAgainQ[ _ ] := False;
loadAgainQ // endDefinition;


(* Needs with -> None: AgentTools' context is not added to $ContextPath, so the user's session does not see its symbols.
   AgentTools may already be loaded (by the user, for its own MCP server, or by the front end at startup: the AI Settings
   preferences use it). One that is too old is never reloaded (it may be in use), unless a developer set
   AGENTTOOLS_DIRECTORY to an AgentTools with StartMCPSocketServer (reloadAgentTools). *)
loadAgentTools0 // beginDefinition;

loadAgentTools0[ ] := Catch @ Module[ { paclet },
    If[ ! agentToolsLoadedQ[ ],
        paclet = findAgentTools[ ];
        If[ paclet === None,
            Throw @ Failure[ "AgentToolsMissing", <|
                "MessageTemplate" -> "No AgentTools paclet with StartMCPSocketServer is installed."
            |> ]
        ];
        Quiet @ Needs[ $mcpAgentToolsContext -> None ]
    ];
    If[ ! socketServerFunctionQ[ ] && StringQ @ agentToolsDirectory[ ], reloadAgentTools[ ] ];
    If[ ! socketServerFunctionQ[ ],
        Throw[ $agentToolsLoaded = Failure[ "AgentToolsTooOld", <|
            "MessageTemplate" -> "The loaded AgentTools paclet has no StartMCPSocketServer.",
            "Directory"       -> agentToolsDirectory[ ]
        |> ] ]
    ];
    $agentToolsLoaded = True
];

loadAgentTools0 // endDefinition;


agentToolsLoadedQ // beginDefinition;
agentToolsLoadedQ[ ] := MemberQ[ $Packages, $mcpAgentToolsContext ];
agentToolsLoadedQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*findAgentTools*)

(* The AgentTools paclet that Needs loads, if it declares StartMCPSocketServer: older versions (such as the one that comes
   with Wolfram 15.0) are never loaded. For development, the environment variable AGENTTOOLS_DIRECTORY may point to an
   AgentTools paclet directory (the one containing PacletInfo.wl), which is then loaded with PacletDirectoryLoad, like
   ACPLINK_DIRECTORY for ACPLink (State.wl). *)
findAgentTools // beginDefinition;

findAgentTools[ ] := Module[ { dir, paclet },
    dir = agentToolsDirectory[ ];
    If[ StringQ @ dir, Quiet @ PacletDirectoryLoad @ dir ];
    paclet = First[ PacletFind[ "Wolfram/AgentTools" ], None ];
    If[ declaresSocketServerQ @ paclet, paclet, None ]
];

findAgentTools // endDefinition;


(* AGENTTOOLS_DIRECTORY, if it names a paclet directory, else None *)
agentToolsDirectory // beginDefinition;

agentToolsDirectory[ ] := With[ { dir = Environment[ "AGENTTOOLS_DIRECTORY" ] },
    If[ StringQ @ dir && FileExistsQ @ FileNameJoin @ { dir, "PacletInfo.wl" }, dir, None ]
];

agentToolsDirectory // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*reloadAgentTools*)

(* A developer's AGENTTOOLS_DIRECTORY replaces a loaded AgentTools that is too old, typically the installed one that a
   front end's kernel loads at startup: if the directory holds an AgentTools with StartMCPSocketServer that Needs would
   load (findAgentTools, which also PacletDirectoryLoad's it), it is loaded with Get, whose loader replaces the
   definitions of the loaded one. PreemptProtect: no preemptive evaluation (such as a Dynamic of the AI Settings, which
   use AgentTools) may run while its symbols are cleared and defined again; the Block keeps its context off
   $ContextPath, like Needs[... -> None]. *)
reloadAgentTools // beginDefinition;

reloadAgentTools[ ] := With[ { paclet = findAgentTools[ ] },
    If[ paclet =!= None,
        getAgentTools[ ];
        acpLog[ "MCPAgentToolsReloaded", <| "Version" -> Replace[ Quiet @ paclet[ "Version" ], Except[ _String ] -> None ] |> ]
    ]
];

reloadAgentTools // endDefinition;


getAgentTools // beginDefinition;
getAgentTools[ ] := PreemptProtect @ Block[ { $ContextPath = $ContextPath }, Quiet @ Get @ $mcpAgentToolsContext ];
getAgentTools // endDefinition;


(* The paclet's kernel extension lists the function in its "Symbols" (read from PacletInfo.wl: nothing is loaded) *)
declaresSocketServerQ // beginDefinition;

declaresSocketServerQ[ paclet_PacletObject ] := MemberQ[
    Flatten @ Cases[
        Replace[ Quiet @ paclet[ "Extensions" ], Except[ _List ] -> { } ],
        { "Kernel", opts___ } :> Lookup[ Cases[ { opts }, _Rule | _RuleDelayed ], "Symbols", { } ]
    ],
    $mcpServerFunction
];

declaresSocketServerQ[ _ ] := False;

declaresSocketServerQ // endDefinition;


(* Names does not create the symbol, and an AgentTools without the function has no such symbol *)
socketServerFunctionQ // beginDefinition;

socketServerFunctionQ[ ] := Names[ $mcpServerFunction ] =!= { } &&
    MemberQ[ Quiet @ Keys @ Options @ agentTools[ "StartMCPSocketServer" ], "EvaluationFunction" ];

socketServerFunctionQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*agentTools*)

(* agentTools["StartMCPSocketServer"] gives Wolfram`AgentTools`StartMCPSocketServer. Only after loadAgentTools[] gave
   True: Symbol would create the symbol otherwise. *)
agentTools // beginDefinition;
agentTools[ name_String ] := Symbol[ $mcpAgentToolsContext <> name ];
agentTools // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Server*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPEnsureServer*)

(* Called by acpConnect (in the pump) for a local window that offers the server: starts the kernel's server unless it
   runs, loading AgentTools the first time (about 3.5 s from a source checkout). Gives the server record, a Failure, or
   Missing["ChatbookEvaluation"] while the pump interrupts a Chatbook evaluation (chatbookEvaluationQ: the tools can't
   be resolved then, and acpConnect tries again shortly); never throws. A server that no longer runs (e.g. deleted by
   hand) is replaced; connections that offered the old one keep its URL, which no longer answers. Once the kernel held
   too many file descriptors (fdLimitReachedQ, also checked here), no server is started for the rest of the kernel
   session. *)
acpMCPEnsureServer // beginDefinition;

acpMCPEnsureServer[ ] := acpCatchAll[
    ensureServer[ ],
    (
        acpLog[ "MCPServerFailed", <| "Code" -> "Internal" |> ];
        Failure[ "MCPServerFailed", <| "MessageTemplate" -> "The MCP server of the notebook tools could not be started." |> ]
    ) &
];

acpMCPEnsureServer // endDefinition;


ensureServer // beginDefinition;

ensureServer[ ] := Catch @ Module[ { load, start, state, seconds, object },
    (* a connect is about to give a connection its token: housekeeping's idle stop starts counting again *)
    If[ serverRunningQ[ ], $mcpIdleSince = None; Throw @ $mcpServer ];
    If[ TrueQ @ $mcpFdLimitReached || fdLimitReachedQ[ ],
        Throw @ Failure[ "MCPServerFdLimit", <|
            "MessageTemplate" -> "The MCP server of the notebook tools is off: the kernel has too many open files."
        |> ]
    ];
    If[ chatbookEvaluationQ[ ], Throw @ Missing[ "ChatbookEvaluation" ] ];
    load = loadAgentTools[ ];
    If[ FailureQ @ load, noteUnavailable @ load; Throw @ load ];
    acpMCPStopServer[ ];
    start   = AbsoluteTime[ ];
    state   = resolveToolState[ ];
    seconds = Round[ AbsoluteTime[ ] - start, 0.001 ];
    If[ ! MatchQ[ state, KeyValuePattern[ "Tools" -> _Association ] ],
        acpLog[ "MCPServerFailed", <| "Code" -> "Tools" |> ];
        Throw @ Failure[ "MCPServerFailed", <|
            "MessageTemplate" -> "The MCP server of the notebook tools could not be started."
        |> ]
    ];
    object = startServer @ state;
    If[ ! serverObjectQ @ object,
        acpLog[ "MCPServerFailed", <| "Code" -> failureCode @ object |> ];
        Throw @ Failure[ "MCPServerFailed", <|
            "MessageTemplate" -> "The MCP server of the notebook tools could not be started."
        |> ]
    ];
    $mcpServer = <|
        "Object"    -> object,
        "URL"       -> object[ "URL" ],
        "Port"      -> object[ "Port" ],
        "StartedAt" -> AbsoluteTime[ ],
        "ToolState" -> state
    |>;
    $mcpLastFdCheck = AbsoluteTime[ ];
    acpLog[ "MCPServerStarted", <|
        "Port"        -> $mcpServer[ "Port" ],
        "Tools"       -> Length @ state[ "Tools" ],
        "ToolSeconds" -> seconds
    |> ];
    $mcpServer
];

ensureServer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*startServer*)

(* An in-memory MCPServerObject with the tools of state (resolveToolState: the LLMTools themselves) and the
   instructions, on 127.0.0.1 and a free port. The handler authenticates with acpMCPAuthorizedQ and queues tool calls
   with acpMCPEnqueue. Messages are quieted and throws caught: a failure is logged ("MCPServerFailed") and the window
   connects without MCP servers. "Prompts" comes first in "LLMEvaluator": the 16.0 kernel does not find it after
   "Tools" with the nested KeyValuePattern of AgentTools' property lookup (the initialize result then has no
   instructions). *)
startServer // beginDefinition;

startServer[ state_Association ] := Quiet @ acpCatchAll @ agentTools[ "StartMCPSocketServer" ][
    agentTools[ "MCPServerObject" ][ <|
        "Name"          -> $acpMCPServerName,
        "Location"      -> None,
        "ServerVersion" -> chatbookVersion[ ],
        "LLMEvaluator"  -> <| "Prompts" -> mcpInstructions @ state[ "Tools" ], "Tools" -> Values @ state[ "Tools" ] |>
    |> ],
    "Authentication"     -> acpMCPAuthorizedQ,
    "EvaluationFunction" -> acpMCPEnqueue,
    "Path"               -> $mcpPath
];

startServer // endDefinition;


chatbookVersion // beginDefinition;
chatbookVersion[ ] := Replace[ Quiet @ $thisPaclet[ "Version" ], Except[ _String ] -> "0" ];
chatbookVersion // endDefinition;


serverObjectQ // beginDefinition;

serverObjectQ[ object: h_Symbol[ _Association ] ] :=
    SymbolName @ h === "MCPSocketServerObject" && StringQ @ Quiet @ object[ "URL" ] && IntegerQ @ Quiet @ object[ "Port" ];

serverObjectQ[ _ ] := False;

serverObjectQ // endDefinition;


serverRunningQ // beginDefinition;
serverRunningQ[ ] := AssociationQ @ $mcpServer && TrueQ @ Quiet @ $mcpServer[ "Object" ][ "Running" ];
serverRunningQ // endDefinition;


(* The tag of a failure, for the debug log (AgentTools' failures name no tokens: the server authenticates with a
   function) *)
failureCode // beginDefinition;
failureCode[ Failure[ tag_, ___ ] ] := tag;
failureCode[ other_ ] := ToString[ Head @ other, InputForm ];
failureCode // endDefinition;


noteUnavailable // beginDefinition;

noteUnavailable[ failure_ ] := If[ ! TrueQ @ $mcpUnavailableLogged,
    $mcpUnavailableLogged = True;
    acpLog[ "MCPServerUnavailable", <| "Code" -> failureCode @ failure |> ]
];

noteUnavailable // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPStopServer*)

(* Stops the kernel's server (housekeeping, when it is idle or the kernel holds too many file descriptors; tests,
   debugging); the next connect of a window starts a new one. AgentTools answers the calls it still has with an error,
   and the queued ones are dropped. Never from the server's handler: DeleteObject closes the listener. *)
acpMCPStopServer // beginDefinition;

acpMCPStopServer[ ] := Module[ { server },
    server = PreemptProtect @ With[ { s = $mcpServer }, $mcpServer = None; $mcpIdleSince = None; s ];
    If[ AssociationQ @ server,
        Quiet @ DeleteObject @ server[ "Object" ];
        PreemptProtect[ $mcpQueue = { }; $mcpResponders = <| |> ]
    ];
    Null
];

acpMCPStopServer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPServer*)

(* The kernel's MCPSocketServerObject (for debugging: its "Port", "URL", "Running", "PendingRequests"), or None *)
acpMCPServer // beginDefinition;
acpMCPServer[ ] := If[ AssociationQ @ $mcpServer, $mcpServer[ "Object" ], None ];
acpMCPServer // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Settings*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPEnabledQ*)

(* Whether the window settings offer the server to the agent (its ID): "ACPMCPServer" -> True does, False doesn't, and
   Automatic does for every agent but OpenCode, and for OpenCode when Chatbook starts its own program
   (acpOwnAgentCommandQ): OpenCode's evaluator asks only because of the "ask" rule in OPENCODE_CONFIG_CONTENT, which
   reaches OpenCode's own program, but not necessarily one that a command line such as docker, env or ssh starts. The
   other agents ask (or not) according to their own permission modes. Pure (the handler uses it). *)
acpMCPEnabledQ // beginDefinition;

acpMCPEnabledQ[ agent_, settings_Association ] := Replace[
    Lookup[ settings, "ACPMCPServer", Automatic ],
    { True -> True, False -> False, _ :> agent =!= "OpenCode" || acpOwnAgentCommandQ[ agent, settings ] }
];

acpMCPEnabledQ[ agent_, _ ] := acpMCPEnabledQ[ agent, <| |> ];

acpMCPEnabledQ // endDefinition;


(* A window that offers the server to its agent: a local one (a remote agent can't reach this computer's 127.0.0.1)
   whose settings offer it *)
mcpWindowQ // beginDefinition;

mcpWindowQ[ window_Association ] :=
    ! acpRemoteQ @ window && acpMCPEnabledQ[ Lookup[ window, "Agent", $acpDefaultAgent ], Lookup[ window, "Settings", <| |> ] ];

mcpWindowQ[ _ ] := False;

mcpWindowQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tools*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*resolveToolState*)

(* The tools that the server offers: the Notebook Assistant's, as its chat settings resolve them (selectTools), with the
   user's tool selections and tool options (ToolSelections, ToolSelectionType and ToolOptions, which the tool manager
   keeps for the front end) except $mcpLeftOutTools, with the notebook tools if notebook editing is on (NotebookEditing),
   and the evaluator's options of the Notebook Assistant (in session mode, in the user's kernel
   session, with the expression URI prompt: the window shows the expressions of expression URIs in the agent's answers
   and in its code, see Rendering.wl's withCodeAsWritten). Gives <| "Tools" -> $selectedTools without $mcpLeftOutTools
   (name -> LLMTool), "ToolOptions" -> $toolOptions, "Settings" -> the resolved chat settings |>, read inside the chat
   evaluation block that resolved them; the tools read them at call time (withToolState). Resolved once per server start
   (in the pump, by acpConnect, never while it interrupts a Chatbook evaluation: chatbookEvaluationQ), so the tool list
   is fixed while the server runs: a change of these settings takes effect when the server starts again.
   The tools do not depend on the model, so it is given (LLMKit's fallback model) and marked as resolved: LLMKit's
   default model takes a network request to look up the first time (seconds, in a kernel with a front end).
   Notebook editing is on by default, except in a front end without snapshots (15.0, the stock 16.0.0), where it is a
   preview that the user turns on (notebookEditingQ). Without it, and without a front end (notebookToolsSupportedQ), the
   server offers the other tools, NotebookReader among them. *)
resolveToolState // beginDefinition;

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
resolveToolState[ ] := acpIsolated @ ChatEvaluationBlock[
    <|
        "Tools"       -> KeyDrop[ $selectedTools, $mcpLeftOutTools ],
        "ToolOptions" -> $toolOptions,
        "Settings"    -> $ChatHandlerData[ "ChatNotebookSettings" ]
    |>,
    mergeChatSettings @ {
        frontEndToolSettings[ ],
        $notebookAssistanceBaseSettings,
        <|
            "WorkspaceChat" -> True,
            "ToolsEnabled"  -> True,
            "Model"         -> <|
                "Service"       -> "LLMKit",
                "Name"          -> Wolfram`Chatbook`Models`Private`$fallbackLLMKitModelName,
                "ResolvedModel" -> True
            |>
        |>
    }
];
(* :!CodeAnalysis::EndBlock:: *)

resolveToolState // endDefinition;


(* Whether this (preemptive) evaluation interrupted a Chatbook evaluation on the main link, such as a chat that waits
   for its answer: that evaluation's catchTop and withChatState are Blocked to # & meanwhile, so a chat evaluation block
   (resolveToolState) would neither scope the chat state nor catch its failures, and would change that chat's state *)
chatbookEvaluationQ // beginDefinition;
chatbookEvaluationQ[ ] := OwnValues @ catchTop =!= { } || OwnValues @ withChatState =!= { };
chatbookEvaluationQ // endDefinition;


(* The user's tool settings for the front end. Read one at a time: AbsoluteCurrentChatSettings @ $FrontEnd would resolve
   all of the settings, the model too (a network request the first time). *)
frontEndToolSettings // beginDefinition;

frontEndToolSettings[ ] := If[ $FrontEnd === Null,
    <| |>,
    Select[
        AssociationMap[
            CurrentChatSettings[ $FrontEnd, # ] &,
            { "ToolSelections", "ToolSelectionType", "ToolOptions", "NotebookEditing" }
        ],
        AssociationQ @ # || BooleanQ @ # &
    ]
];

frontEndToolSettings // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mcpInstructions*)

(* The server's instructions for the tools that it offers *)
mcpInstructions // beginDefinition;

mcpInstructions[ tools_Association ] := Block[ { $selectedTools = tools },
    StringRiffle[
        {
            $mcpInstructions,
            If[ TrueQ @ notebookToolsSelectedQ[ ],
                Splice @ {
                    $mcpNotebookInstructions,
                    If[ Wolfram`Chatbook`Tools`NotebookTools`notebookEditingPreviewQ[ ],
                        $mcpStagedEditsInstructions,
                        $mcpShownEditsInstructions
                    ]
                },
                Nothing
            ],
            If[ KeyExistsQ[ tools, "WolframLanguageEvaluator" ], $mcpEvaluatorInstructions, Nothing ],
            $mcpWaitInstructions,
            (* the cell syntax of the notebook tools, "" without them, and the links that stand for graphics in cells *)
            Replace[ $basePromptComponents[ "CellSyntax" ], "" -> Nothing ],
            If[ TrueQ @ notebookToolsSelectedQ[ ], $basePromptComponents[ "ExpressionURIs" ], Nothing ]
        },
        "\n"
    ]
];

mcpInstructions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withToolState*)

(* Evaluates eval with the state that the tools read at call time, as in a Notebook Assistant chat: the resolved chat
   settings in $ChatHandlerData with the ConversationUUID chat (the notebook tools keep their snapshots and shown diffs
   per chat: currentChat in Tools/NotebookTools.wl), the selected tools and their options, a base prompt builder of its
   own (so that CellToString's bookkeeping does not reach a chat that the call interrupted), the sources of citations
   (Wolfram|Alpha's results are added to them, as in a chat), $WorkspaceChat (the notebook the user is working in is
   the focused notebook, as for the Notebook Assistant), and $chatStopRequested (the Stop of the Notebook Assistant's
   chats is not this window's: acpMCPShowEdits). Without a server (no state) the tools see no settings. *)
withToolState // beginDefinition;
withToolState // Attributes = { HoldRest };

withToolState[ chat_, eval_ ] := With[ { state = toolState[ ] },
    Block[
        {
            $ChatHandlerData   = <| "ChatNotebookSettings" -> <| state[ "Settings" ], "ConversationUUID" -> chat |> |>,
            $selectedTools     = state[ "Tools" ],
            $toolOptions       = state[ "ToolOptions" ],
            $sources           = <| |>,
            $WorkspaceChat     = True,
            $chatStopRequested = False
        },
        withBasePromptBuilder @ eval
    ]
];

withToolState // endDefinition;


toolState // beginDefinition;

toolState[ ] := Replace[
    $mcpServer,
    {
        KeyValuePattern[ "ToolState" -> state_Association ] :> state,
        _ -> <| "Tools" -> <| |>, "ToolOptions" -> <| |>, "Settings" -> <| |> |>
    }
];

toolState // endDefinition;


(* The ConversationUUID of an ACP window's chat (UI.wl's acpNotebookOptions gives every window one; New and restoring a
   session start a new one), or None. Makes front end calls. *)
windowChat // beginDefinition;
windowChat[ nbo_NotebookObject ] := Replace[
    Quiet @ CurrentValue[ nbo, { TaggingRules, "ChatNotebookSettings", "ConversationUUID" } ],
    Except[ _String ] -> None
];
windowChat[ _ ] := None;
windowChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*mcpResult*)

(* A tool's result as AgentTools is to send it. The tools give an error as <| "Result" -> Failure[ ... ], "String" ->
   the error text |>, which AgentTools would send as a plain result (an Association: its "String", without isError); as
   a Failure with the text as its "String", it is sent as the text with isError. *)
mcpResult // beginDefinition;

mcpResult[ KeyValuePattern @ { "Result" -> Failure[ tag_, data_Association ], "String" -> text_String } ] :=
    Failure[ tag, <| data, "String" -> text |> ];

mcpResult[ result_ ] := result;

mcpResult // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPShowEdits*)

(* Shows the user the edits that the tool calls of the window nbo made and that were not shown after their call (new
   notebooks, files, any that could not be shown then, and all edits where the front end makes no snapshots), and has
   the edits applied that the user lets be applied without asking ("AutoApplyNotebookEdits"): showChatEdits for each
   chat that its calls ran for since the last time, as a main link job (it makes front end calls). Called when a turn
   of the window ends (UI.wl's acpFinalizeTurn, also after a stop or an error), before its chat is cleared (New,
   restoring a session, clearWindowCells), and when its connection ended (pruneTokens: also a closed window). stopped:
   whether the user stopped the turn. Then the edits wait for the user in any case, as after Stop in a Notebook
   Assistant chat, and also if the calls' turn did not end by itself (one argument). An abort (Alt+.) waits until all
   edits are shown, as in a Notebook Assistant chat: the job is not run again, and the hidden copy of a notebook that it
   left out would keep other chats from editing that notebook (requireEditable). Only queues, so it can be called from a
   preemptive evaluation; nothing if no calls ran for the window. *)
acpMCPShowEdits // beginDefinition;

acpMCPShowEdits[ nbo_ ] := acpMCPShowEdits[ nbo, True ];

acpMCPShowEdits[ nbo_NotebookObject, stopped: True|False ] := Module[ { chats },
    PreemptProtect[ chats = Lookup[ $mcpWindowChats, nbo, { } ]; KeyDropFrom[ $mcpWindowChats, nbo ] ];
    Scan[
        Function[ chat,
            acpMainLinkRun[
                nbo,
                withToolState[ chat, Block[ { $chatStopRequested = stopped }, AbortProtect @ showChatEdits[ ] ] ],
                "ShowEdits"
            ]
        ],
        chats
    ]
];

acpMCPShowEdits[ _, _ ] := Null;

acpMCPShowEdits // endDefinition;


(* A call ran for the window's chat: its edits are shown by acpMCPShowEdits *)
noteWindowChat // beginDefinition;
noteWindowChat[ nbo_NotebookObject, chat_ ] :=
    PreemptProtect[ $mcpWindowChats[ nbo ] = Union[ Lookup[ $mcpWindowChats, nbo, { } ], { chat } ] ];
noteWindowChat[ _, _ ] := Null;
noteWindowChat // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpNotebookTitles*)

(* The notebooks that a permission request names (Connection.wl's resolvePermissionNotebooks, in the pump), for the
   permission panel: spec -> <| "ID", "Title" |> for each argument that names a notebook as the notebook tools would
   take it for the chat of the window nbo (Tools/NotebookTools.wl's resolveNotebook: a snapshot handle of the chat, or
   an id, a window title or a file of an open notebook): "ID" is the handle or the notebook's id. The others (errors, a
   .nb file that is not open) are left out. Makes front end calls; never throws; <| |> without a front end. *)
acpNotebookTitles // beginDefinition;

acpNotebookTitles[ specs: { ___String } ] := acpNotebookTitles[ specs, None ];

acpNotebookTitles[ { }, _ ] := <| |>;

acpNotebookTitles[ _List, _ ] /; $FrontEnd === Null := <| |>;

acpNotebookTitles[ specs: { __String }, nbo_ ] := Replace[
    acpCatchAll @ withToolState[ windowChat @ nbo, Association[ notebookTitle /@ specs ] ],
    Except[ _Association ] -> <| |>
];

acpNotebookTitles // endDefinition;


(* The notebook tools (Tools/NotebookTools.wl) resolve the argument: their private functions, by full name *)
(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
notebookTitle // beginDefinition;

notebookTitle[ spec_String ] := Replace[
    Quiet @ Catch[
        Wolfram`Chatbook`Tools`NotebookTools`Private`resolveNotebook[ spec, True ],
        Wolfram`Chatbook`Tools`NotebookTools`Private`$toolErrorTag,
        Missing[ "NotFound" ] &
    ],
    {
        handle_String :> spec -> <|
            "ID"    -> handle,
            "Title" -> Wolfram`Chatbook`Tools`NotebookTools`Private`$snapshots[ handle, "Title" ]
        |>,
        KeyValuePattern @ { "SourceID" -> id_String, "Title" -> title_String } :>
            spec -> <| "ID" -> id, "Title" -> title |>,
        _ -> Nothing
    }
];

notebookTitle // endDefinition;
(* :!CodeAnalysis::EndBlock:: *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tokens*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPConnectionStarted*)

(* acpConnect claimed the connection conn for the window. If the window offers the server and the server runs, the
   connection gets its token now, before "initialize" is sent (whose response starts the session). Gives the token or
   None, and never throws: without a token the sessions get no MCP servers. *)
acpMCPConnectionStarted // beginDefinition;

acpMCPConnectionStarted[ nbo_NotebookObject, conn_ ] :=
    If[ AssociationQ @ $mcpServer && mcpWindowQ @ acpWindowGet @ nbo,
        acpCatchAll[ issueToken[ nbo, conn ], (acpLog[ "MCPServerFailed", <| "Code" -> "Token" |> ]; None) & ],
        None
    ];

acpMCPConnectionStarted // endDefinition;


issueToken // beginDefinition;

issueToken[ nbo_NotebookObject, conn_ ] := With[ { token = newToken[ ] },
    PreemptProtect[ $mcpTokens[ token ] = <| "Window" -> nbo, "Connection" -> conn, "IssuedAt" -> AbsoluteTime[ ] |> ];
    noteEvaluator @ nbo;
    token
];

issueToken // endDefinition;


(* The pump button must be evaluated by this kernel, the one of the ACP windows (every window uses the kernel that
   holds its state: acpCurrentEvaluator in UI.wl). In a notebook front end's kernel (acpConnect runs in the pump, where
   front end calls are fine), the first window that gets a token tells its name: the kernel's name is never guessed. *)
noteEvaluator // beginDefinition;

noteEvaluator[ nbo_NotebookObject ] := If[ ! StringQ @ $mcpEvaluator && notebookFrontEndQ[ ],
    With[ { evaluator = windowEvaluator @ nbo }, If[ StringQ @ evaluator, $mcpEvaluator = evaluator ] ]
];

noteEvaluator // endDefinition;


windowEvaluator // beginDefinition;
windowEvaluator[ nbo_NotebookObject ] := Quiet @ AbsoluteCurrentValue[ nbo, Evaluator ];
windowEvaluator // endDefinition;


(* 256 bits from a cryptographic random source (the key of a new AES-256 key) as 64 hexadecimal digits, like the tokens
   of AgentTools' StartMCPSocketServer *)
newToken // beginDefinition;

newToken[ ] := Enclose[
    Module[ { bytes },
        bytes = ConfirmBy[ GenerateSymmetricKey[ ][ "Key" ], ByteArrayQ, "Key" ];
        ConfirmAssert[ Length @ bytes === 32, "KeyLength" ];
        StringJoin @ IntegerString[ Normal @ bytes, 16, 2 ]
    ],
    throwInternalFailure
];

newToken // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPAuthorizedQ*)

(* The server's "Authentication" function, called in the SocketListen handler with the request's bearer token (or
   None): True only for the token of a connection that is still its window's connection, in a window that still offers
   the server. A pure lookup. *)
acpMCPAuthorizedQ // beginDefinition;
acpMCPAuthorizedQ[ token_String ] := tokenValidQ @ Lookup[ $mcpTokens, token, None ];
acpMCPAuthorizedQ[ _ ] := False;
acpMCPAuthorizedQ // endDefinition;


(* A token's entry (or a queued call's "Caller") is valid while its window's "Connection" is that connection and the
   window offers the server: turning "ACPMCPServer" off (or a command line that does not run the agent's own program)
   revokes it at once, although the window only reconnects after a running turn *)
tokenValidQ // beginDefinition;

tokenValidQ[ KeyValuePattern @ { "Window" -> nbo_NotebookObject, "Connection" -> conn_ } ] :=
    conn =!= None && With[ { window = acpWindowGet @ nbo },
        AssociationQ @ window && Lookup[ window, "Connection", None ] === conn && mcpWindowQ @ window
    ];

tokenValidQ[ _ ] := False;

tokenValidQ // endDefinition;


(* The token of the window's connection, or None *)
windowToken // beginDefinition;

windowToken[ window_Association ] := With[
    { nbo = Lookup[ window, "Notebook", None ], conn = Lookup[ window, "Connection", None ] },
    If[ conn === None,
        None,
        First[ Keys @ Select[ $mcpTokens, MatchQ[ KeyValuePattern @ { "Window" -> nbo, "Connection" -> conn } ] ], None ]
    ]
];

windowToken // endDefinition;


(* Forgets revoked tokens. The edits that calls of their connections made and that were not shown yet (the connection
   ended outside of a turn, or the window was closed) are shown now, and wait for the user. Known edge case: if the
   agent dies during a turn, this can come before the turn's end (acpFinalizeTurn), which would have applied them. *)
pruneTokens // beginDefinition;

pruneTokens[ ] := Module[ { revoked },
    PreemptProtect[
        revoked    = Select[ $mcpTokens, ! tokenValidQ @ # & ];
        $mcpTokens = KeyDrop[ $mcpTokens, Keys @ revoked ]
    ];
    Scan[ acpMCPShowEdits, DeleteDuplicates @ Lookup[ Values @ revoked, "Window", { } ] ]
];

pruneTokens // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Session Parameters*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPServersParam*)

(* The "mcpServers" parameter of session/new, session/load and session/resume (the same entry for all three). Pure, so
   it can be used in reader handlers: { } for a remote window, with the setting off, without a server or a token for the
   window's connection, or when the agent does not support HTTP MCP servers (agentCapabilities.mcpCapabilities.http is
   true or an object). *)
acpMCPServersParam // beginDefinition;

acpMCPServersParam[ nbo_NotebookObject ] := acpMCPServersParam @ acpWindowGet @ nbo;

acpMCPServersParam[ window_Association ] := Module[ { token },
    If[ ! AssociationQ @ $mcpServer || ! mcpWindowQ @ window || ! httpCapableQ @ window, Return[ { }, Module ] ];
    token = windowToken @ window;
    If[ ! StringQ @ token, Return[ { }, Module ] ];
    {
        <|
            "type"    -> "http",
            "name"    -> $acpMCPServerName,
            "url"     -> $mcpServer[ "URL" ],
            "headers" -> { <| "name" -> "Authorization", "value" -> "Bearer " <> token |> }
        |>
    }
];

acpMCPServersParam[ _ ] := { };

acpMCPServersParam // endDefinition;


httpCapableQ // beginDefinition;

httpCapableQ[ window_Association ] := MatchQ[
    Lookup[ window, "Capabilities", None ],
    KeyValuePattern[ "mcpCapabilities" -> KeyValuePattern[ "http" -> True | _Association ] ]
];

httpCapableQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Queue*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPEnqueue*)

(* The server's "EvaluationFunction". AgentTools calls it with the info of a deferred tools/call (or prompts/get): in
   the SocketListen handler, or, for a request pipelined behind an earlier one, in the evaluation that answered the
   earlier one (e.g. a drain). It only queues the call and schedules acpMCPKick: no front end calls, no waiting. *)
acpMCPEnqueue // beginDefinition;

acpMCPEnqueue[ info_Association ] := (
    queueCall @ info;
    acpSchedule @ acpMCPKick[ ];
    Null
);

acpMCPEnqueue // endDefinition;


(* Appends the call to the queue and gives its ID. The queue never holds the bearer token: the evaluation stack of a
   drain would show it, and so would the "Stack" of an internal failure that the debug log records. The call keeps the
   window and connection of its token ("Caller"), which the drain checks with tokenValidQ. AgentTools' response and
   Reject functions hold the token as well (to redact it from AgentTools' own failure data), so they are kept in
   $mcpResponders, and the queued info has stand-ins that call them by the call's ID (callResponder). *)
queueCall // beginDefinition;

queueCall[ info_Association ] := PreemptProtect @ With[ { id = ++$mcpJobCount },
    $mcpResponders[ id ] = KeyTake[ info, { "ResponseFunction", "Reject" } ];
    AppendTo[ $mcpQueue, <|
        "ID"       -> id,
        "Info"     -> <|
            KeyDrop[ info, "Token" ],
            "ResponseFunction" -> Function[ callResponder[ id, "ResponseFunction", ## ] ],
            "Reject"           -> Function[ callResponder[ id, "Reject", ## ] ]
        |>,
        "Caller"   -> tokenCaller @ Lookup[ info, "Token", None ],
        "QueuedAt" -> AbsoluteTime[ ]
    |> ];
    id
];

queueCall // endDefinition;


(* Calls the response or Reject function of the queued call id. Once the call has left the queue (or the server was
   stopped) it does nothing and gives Null, like AgentTools' own functions for a call that was answered already.
   Quietly: the message of an internal error of AgentTools' while it answers has failure data whose "Stack" shows these
   functions with the token, and must not reach the debug log (the response function's Failure says that it failed). *)
callResponder // beginDefinition;
callResponder[ id_Integer, key_String, args___ ] := Quiet @ Lookup[ Lookup[ $mcpResponders, id, <| |> ], key, Null & ][ args ];
callResponder // endDefinition;


tokenCaller // beginDefinition;

tokenCaller[ token_String ] := Replace[
    Lookup[ $mcpTokens, token, None ],
    entry_Association :> KeyTake[ entry, { "Window", "Connection" } ]
];

tokenCaller[ _ ] := None;

tokenCaller // endDefinition;


(* Whether the pump must keep running for the MCP server (State.wl's publisherNeededQ): calls or other main link jobs
   wait in the queue (the watchdog may have to trigger the drain again), or the server runs (housekeeping stops it when
   it is no longer used, and watches the kernel's file descriptors meanwhile) *)
acpMCPPendingQ // beginDefinition;
acpMCPPendingQ[ ] := waitingQ[ ] || AssociationQ @ $mcpServer;
acpMCPPendingQ // endDefinition;


(* Whether tool calls or other main link jobs wait for the drain *)
waitingQ // beginDefinition;
waitingQ[ ] := $mcpQueue =!= { } || $mcpJobs =!= { };
waitingQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMainLinkRun*)

(* Queues eval as a main link job of the window nbo's kernel and schedules acpMCPKick: the drain (the pump button's
   queued evaluation, see acpMCPKick) runs it once the tool calls and jobs queued before it have run, inside
   acpIsolatedAbortable, so that the front end's Dynamics, the pump and ACPLink's readers keep running meanwhile and
   Alt+. aborts it. A job is taken out of the queue before it runs: an aborted job is not run again (eval cleans up
   itself, e.g. with WithCleanup). Without a notebook front end the pump runs it. For work that makes front end calls
   and can take seconds, which no preemptive evaluation may do (Attachments.wl's preparation of a message's
   attachments). Called from a preemptive evaluation (the Send button): it only queues; the window names the kernel of
   the pump button (noteEvaluator). *)
acpMainLinkRun // beginDefinition;
acpMainLinkRun // Attributes = { HoldRest };

acpMainLinkRun[ nbo_NotebookObject, eval_ ] := acpMainLinkRun[ nbo, eval, "Job" ];

acpMainLinkRun[ nbo_NotebookObject, eval_, label_String ] := (
    noteEvaluator @ nbo;
    PreemptProtect @ AppendTo[
        $mcpJobs,
        <| "ID" -> ++$mcpJobCount, "Eval" -> HoldComplete @ eval, "Label" -> label, "QueuedAt" -> AbsoluteTime[ ] |>
    ];
    acpSchedule @ acpMCPKick[ ];
    Null
);

acpMainLinkRun // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPKick*)

(* Runs in the pump (scheduled by acpMCPEnqueue; also housekeeping's retrigger). In a notebook front end's kernel it
   fires the pump button, whose queued evaluation drains the queue on the main link; without one it drains the queue
   right here. A running drain takes new calls itself. *)
acpMCPKick // beginDefinition;

acpMCPKick[ ] := Which[
    ! waitingQ[ ] || TrueQ @ $mcpDraining,
        Null,
    notebookFrontEndQ[ ],
        $mcpLastKick = AbsoluteTime[ ];
        triggerDrain[ ],
    True,
        $mcpLastKick = AbsoluteTime[ ];
        drainQueue[ "Pump" ]
];

acpMCPKick // endDefinition;


(* The kernel of a notebook front end. Under UsingFrontEnd (tests, CI) the main evaluation has $Notebooks and a
   FrontEndObject too, but no parent link: firing a queued button in that front end could make it start a kernel. *)
notebookFrontEndQ // beginDefinition;
notebookFrontEndQ[ ] := TrueQ @ $Notebooks && MatchQ[ $FrontEnd, _FrontEndObject ] && MatchQ[ $ParentLink, _LinkObject ];
notebookFrontEndQ // endDefinition;


(* Fires the pump button. If that fails (no pump yet, or its notebook is gone, e.g. after a kernel restart), the pump
   notebook is made again, for the kernel that the ACP windows named ($mcpEvaluator, see noteEvaluator), and its button
   fired once more. If no window has named the kernel (a button for a guessed kernel could send every later drain to
   another kernel), or the button can't be fired, the queue is drained here, in the pump: the front end's Dynamics stop
   while the calls run, but the agent gets its answers. *)
triggerDrain // beginDefinition;

triggerDrain[ ] := Which[
    fireTrigger @ $mcpPumpBox,
        Null,
    ! StringQ @ $mcpEvaluator,
        acpLog[ "MCPPumpFailed", <| "Code" -> "NoEvaluator" |> ];
        drainQueue[ "Pump" ],
    ! fireTrigger @ createPump @ $mcpEvaluator,
        acpLog[ "MCPPumpFailed", <| "Code" -> "Trigger" |> ];
        drainQueue[ "Pump" ]
];

triggerDrain // endDefinition;


fireTrigger // beginDefinition;
fireTrigger[ box_BoxObject ] := TrueQ @ Quiet @ MathLink`CallFrontEnd @ FrontEnd`TriggerControlBoxObject @ box;
fireTrigger[ _ ] := False;
fireTrigger // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Pump Notebook*)

(* Makes the hidden notebook with the queued button and gives the button's BoxObject, or None. The pump notebooks of the
   same kernel are closed first: one that a kernel restart left behind, or an earlier one of this kernel session; those
   of other kernels are left alone. *)
createPump // beginDefinition;

createPump[ evaluator_String ] := Enclose[
    Module[ { closed, nbo, box },
        closed = closePumpNotebooks @ evaluator;
        nbo    = ConfirmMatch[ Quiet @ NotebookPut @ pumpNotebook @ evaluator, _NotebookObject, "Notebook" ];
        box    = ConfirmMatch[
            Quiet @ MathLink`CallFrontEnd @ FrontEnd`BoxReferenceBoxObject[
                FE`BoxReference[ nbo, { { $mcpPumpTag } } ],
                FE`SearchStart -> "StartFromBeginning",
                FE`SearchStop  -> "StopAtEnd"
            ],
            _BoxObject,
            "BoxObject"
        ];
        $mcpPumpNotebook = nbo;
        $mcpPumpBox      = box;
        acpLog[ "MCPPumpCreated", <| "Closed" -> closed |> ];
        box
    ],
    None &
];

createPump // endDefinition;


(* Invisible, never saved, excluded from AI (the notebook tools list only visible notebooks anyway), and evaluated by
   the kernel of the ACP windows: the front end's default kernel may be another one. The ButtonFunction names the drain
   by its full name, which the MX build has too. *)
pumpNotebook // beginDefinition;

pumpNotebook[ evaluator_String ] := Notebook[
    {
        Cell[
            BoxData @ ButtonBox[
                "\"ACP MCP\"",
                ButtonFunction :> Wolfram`Chatbook`ACP`Common`acpMCPDrain[ ],
                Evaluator      -> evaluator,
                Method         -> "Queued",
                BoxID          -> $mcpPumpTag
            ],
            "Text",
            CellTags -> $mcpPumpTag
        ]
    },
    Visible      -> False,
    Saveable     -> False,
    Evaluator    -> evaluator,
    WindowTitle  -> "ACP MCP Pump",
    TaggingRules -> <|
        $mcpPumpTag            -> <| "KernelSessionID" -> $SessionID |>,
        "ChatNotebookSettings" -> <| "ExcludeFromChat" -> True |>
    |>
];

pumpNotebook // endDefinition;


(* Closes the pump notebooks of the kernel that the evaluator names and gives their number *)
closePumpNotebooks // beginDefinition;

closePumpNotebooks[ evaluator_String ] := Module[ { pumps },
    pumps = Select[ Replace[ Quiet @ Notebooks[ ], Except[ _List ] -> { } ], pumpNotebookQ[ #, evaluator ] & ];
    Scan[ Quiet @ NotebookClose @ # &, pumps ];
    $mcpPumpNotebook = None;
    $mcpPumpBox      = None;
    Length @ pumps
];

closePumpNotebooks // endDefinition;


pumpNotebookQ // beginDefinition;

pumpNotebookQ[ nbo_NotebookObject, evaluator_String ] := And[
    IntegerQ @ Quiet @ CurrentValue[ nbo, { TaggingRules, $mcpPumpTag, "KernelSessionID" } ],
    Quiet @ AbsoluteCurrentValue[ nbo, Evaluator ] === evaluator
];

pumpNotebookQ // endDefinition;


(* Print, Echo and message cells of the queued evaluations land in the pump notebook (their evaluation notebook): after
   each drain, every cell but the button's is deleted *)
cleanPumpNotebook // beginDefinition;

cleanPumpNotebook[ ] := If[ MatchQ[ $mcpPumpNotebook, _NotebookObject ],
    Quiet @ With[ { cells = Cells @ $mcpPumpNotebook },
        If[ MatchQ[ cells, { _, __ } ],
            NotebookDelete @ Complement[ cells, Cells[ $mcpPumpNotebook, CellTags -> $mcpPumpTag ] ]
        ]
    ]
];

cleanPumpNotebook // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPDrain*)

(* The ButtonFunction of the pump button: drains the queue as a main link evaluation. Isolated like every ACP entry point
   (nothing escapes, messages go to the debug log, chat globals are blocked), but without AbortProtect: Alt+. aborts the
   running call (answered "aborted", see evaluateCall), and an abort between two calls ends the drain (housekeeping
   triggers it again for the calls that are left). *)
acpMCPDrain // beginDefinition;
acpMCPDrain[ ] := acpIsolatedAbortable @ drainQueue[ "MainLink" ];
acpMCPDrain // endDefinition;


(* Runs the queued calls and the other main link jobs (acpMainLinkRun) one after the other, in the order they were
   queued, until both queues are empty: a job that shows the edits of a turn (acpMCPShowEdits) must run before the calls
   of the next turn. One drain runs at a time; calls and jobs queued meanwhile are taken by the running one. A call
   leaves the queue only once it has been dealt with, so a call whose drain was aborted before it started stays queued,
   and one whose drain was aborted after it started has been answered (runJob), so the next drain skips it. mode:
   "MainLink" (the pump button) or "Pump". *)
drainQueue // beginDefinition;

drainQueue[ mode_String ] := Module[ { job, claimed = False },
    (* The claim is made in WithCleanup's first argument, which an abort (Alt+.) can't interrupt, and only a claim
       that was made is released: an abort right after the claim would otherwise leave the drain claimed for good *)
    WithCleanup[
        claimed = claimDrain[ ],
        If[ claimed,
            While[ AssociationQ[ job = nextJob[ ] ],
                If[ KeyExistsQ[ job, "Eval" ], runMainLinkJob[ job, mode ], runQueuedJob[ job, mode ] ]
            ]
        ],
        If[ claimed, $mcpDraining = False ]
    ];
    If[ ! claimed, Return[ Null, Module ] ];
    If[ mode === "MainLink", cleanPumpNotebook[ ] ];
    (* a call may have been queued after the loop's last check, while the drain still counted as running: *)
    If[ waitingQ[ ], drainQueue @ mode ]
];

drainQueue // endDefinition;


(* The call or job that was queued first, or None: calls and jobs take their IDs from the same count, and each queue is
   in the order of its IDs *)
nextJob // beginDefinition;
nextJob[ ] := First[ MinimalBy[ Join[ Take[ $mcpQueue, UpTo[ 1 ] ], Take[ $mcpJobs, UpTo[ 1 ] ] ], #[ "ID" ] & ], None ];
nextJob // endDefinition;


claimDrain // beginDefinition;
claimDrain[ ] := PreemptProtect @ If[ TrueQ @ $mcpDraining, False, $mcpDraining = True ];
claimDrain // endDefinition;


(* An internal error must not leave the agent waiting: the call is then answered with an error (Reject does nothing for
   a call that was answered already) *)
runQueuedJob // beginDefinition;

runQueuedJob[ job_Association, mode_String ] := (
    If[ FailureQ @ acpIsolatedAbortable @ runJob[ job, mode ],
        acpCatchAll @ Quiet @ job[ "Info" ][ "Reject" ][ $mcpFailedText ]
    ];
    PreemptProtect[
        $mcpQueue = DeleteCases[ $mcpQueue, KeyValuePattern[ "ID" -> job[ "ID" ] ] ];
        KeyDropFrom[ $mcpResponders, job[ "ID" ] ]
    ];
    Null
);

runQueuedJob // endDefinition;


(* A main link job (acpMainLinkRun) leaves the queue before it runs, so an abort (Alt+.) does not make the next drain run
   it again *)
runMainLinkJob // beginDefinition;

runMainLinkJob[ job_Association, mode_String ] := Module[ { start },
    PreemptProtect[ $mcpJobs = DeleteCases[ $mcpJobs, KeyValuePattern[ "ID" -> job[ "ID" ] ] ] ];
    start = AbsoluteTime[ ];
    Replace[ job[ "Eval" ], HoldComplete[ eval_ ] :> acpIsolatedAbortable @ eval ];
    acpLog[ "MainLinkJob", <|
        "Label"   -> job[ "Label" ],
        "Mode"    -> mode,
        "Waited"  -> Round[ start - job[ "QueuedAt" ], 0.001 ],
        "Seconds" -> Round[ AbsoluteTime[ ] - start, 0.001 ]
    |> ];
    Null
];

runMainLinkJob // endDefinition;


(* A call is skipped if it is no longer active (answered, cancelled, its client gone, its server stopped), rejected if
   the connection that made it has ended or no longer offers the server (tokenValidQ of its "Caller"), and run
   otherwise: its evaluation expression is evaluated here (evaluateCall) with the state of the calling window's chat
   (withToolState), and AgentTools' response function makes the tool result from the value (mcpResult) and writes the
   answer; then the call's edits of open notebooks are shown (showToolCallEdits), and the window's chat is noted for
   the others (acpMCPShowEdits). The response function gives a Failure for an internal error in
   AgentTools while it claimed or answered the call, which it then answers itself. A call that is still active
   afterwards is rejected in WithCleanup's cleanup, which an abort can't skip: also after a Throw, and after an abort
   that came after the tool ran but before the response function claimed the call, which the next drain would
   otherwise run again. So the agent never waits for nothing, and a tool never runs twice. The log names the tool,
   never its arguments. *)
runJob // beginDefinition;

runJob[ job_Association, mode_String ] := Module[ { info, name, start, window, chat, response },
    info = job[ "Info" ];
    name = Lookup[ info, "Name", None ];
    Which[
        ! TrueQ @ Quiet @ info[ "ActiveQ" ][ ],
            acpLog[ "MCPToolSkipped", <| "Tool" -> name |> ],
        ! tokenValidQ @ Lookup[ job, "Caller", None ],
            info[ "Reject" ][ $mcpEndedText ];
            acpLog[ "MCPToolRejected", <| "Tool" -> name |> ],
        True,
            start  = AbsoluteTime[ ];
            window = job[ "Caller", "Window" ];
            chat   = windowChat @ window;
            noteWindowChat[ window, chat ];
            WithCleanup[
                response = withToolState[ chat, respond @ info ],
                If[ TrueQ @ Quiet @ info[ "ActiveQ" ][ ], info[ "Reject" ][ $mcpFailedText ] ]
            ];
            acpLog[ "MCPToolCall", <|
                "Tool"    -> name,
                "Mode"    -> mode,
                "Status"  -> responseStatus @ response,
                "Waited"  -> Round[ start - job[ "QueuedAt" ], 0.001 ],
                "Seconds" -> Round[ AbsoluteTime[ ] - start, 0.001 ]
            |> ]
    ];
    Null
];

runJob // endDefinition;


(* The tool's value goes to AgentTools' response function as mcpResult gives it, which writes the answer; then the
   call's edits of open notebooks are shown, while the agent goes on (as a Notebook Assistant chat shows them after each
   call) *)
respond // beginDefinition;

respond[ info_Association ] := With[
    {
        response = info[ "ResponseFunction" ][
            mcpResult @ evaluateCall[ Lookup[ info, "Name", None ], info[ "EvaluationExpression" ] ]
        ]
    },
    showToolCallEdits[ ];
    response
];

respond // endDefinition;


(* The value of a call's evaluation expression (HoldCompleteForm[ tool[ arguments ] ] for a tools/call), for the tool
   with that machine name (see $mcpUntrustedTextTools). An abort (Alt+.) gives $Aborted, which the response function
   answers "The tool call was aborted by the user." *)
evaluateCall // beginDefinition;

evaluateCall[ name_, HoldCompleteForm[ eval_ ] ] := CheckAbort[
    If[ MemberQ[ $mcpUntrustedTextTools, name ], withUntrustedContent @ eval, eval ],
    $Aborted
];

evaluateCall // endDefinition;


responseStatus // beginDefinition;
responseStatus[ KeyValuePattern[ "result" -> KeyValuePattern[ "isError" -> True ] ] ] := "Error";
responseStatus[ KeyValuePattern[ "error" -> _ ] ] := "Error";
responseStatus[ _Association ] := "OK";
responseStatus[ _Failure ] := "Error"; (* an internal error in AgentTools: the call was answered with an error *)
(* the response function does nothing for a call that was answered or cancelled (or whose client left) meanwhile *)
responseStatus[ _ ] := "NotSent";
responseStatus // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Documentation Context*)

(* The related documentation of a message (docs/acp-window.md, "Documentation context"): the catalog of Wolfram
   documentation snippets that the Notebook Assistant's "RelatedDocumentationList" prompt generator gives for the typed
   text ("<URI> - <description>" lines), whose snippets the agent retrieves with the server's documentation_lookup tool.
   It goes to the agent as a text block for the model only (Attachments.wl's acpPromptBlocks), so only to the agent of a
   window whose sessions get the server with that tool. The search loads a local embedding model and the vector
   databases the first time in a kernel (8-16 s): acpConnect warms them up once per kernel session, as a main link job
   (acpDocumentationWarmUp), and until that has finished, messages go without a catalog. Warm, the search takes
   0.1-0.4 s, in the pump (UI.wl's acpSendQueuedTurn), before session/prompt is sent. *)
$documentationItems = 50; (* catalog lines at most, as in the Notebook Assistant (DefaultPromptGenerators.wl) *)

(* RelatedDocumentation's own header names the tools as a Notebook Assistant chat does. OpenCode's system prompt tells the
   model that <system-update> blocks are instructions of the harness, not the user's words. OpenCode sends the block as a
   message of its own, before the user's message. *)
$documentationTemplate = StringTemplate[ "\
<system-update>
Here are Wolfram documentation snippets that might be relevant to the user's latest message, as `<URI> - <description>` \
lines. If any of them would help you respond, retrieve them with the documentation_lookup tool of the %%Server%% MCP \
server before responding, passing all the URIs you need in one call (comma-separated). A URI with a `#` fragment gives \
just that snippet; without the fragment you get the whole page, which can be long. Don't retrieve snippets that only \
cover what you already know, or that aren't relevant. Never guess URIs: use the ones listed here%%SearchTool%%.%%FunctionRepository%%

%%Lines%%
</system-update>", Delimiters -> "%%" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpDocumentationWarmUp*)

(* Called by acpConnect (in the pump) once the server runs for a local window's connection: queues the warm-up, once per
   kernel session (again after an aborted one). initializeRelatedDocumentation, as in the Notebook Assistant's warm-up,
   loads the embedding model and opens the vector databases and the snippet indexes, and never downloads them; its
   result says whether they are installed. It runs on the main link (acpMainLinkRun), behind the user's evaluations, and
   the tool calls queued after it wait for it (the first time in a kernel, up to about 9 s). *)
acpDocumentationWarmUp // beginDefinition;

acpDocumentationWarmUp[ nbo_NotebookObject ] := If[ $documentationState === None,
    $documentationState = "WarmingUp";
    acpMainLinkRun[ nbo, documentationWarmUp[ ], "DocumentationWarmUp" ]
];

acpDocumentationWarmUp // endDefinition;


documentationWarmUp // beginDefinition;

documentationWarmUp[ ] := WithCleanup[
    $documentationState = documentationInstalledQ @ initializeRelatedDocumentation @ <| |>;
    acpLog[ "DocumentationWarmUp", <| "Ready" -> $documentationState |> ],
    (* aborted (Alt+.) or failed: tried again at the next connect *)
    If[ $documentationState === "WarmingUp", $documentationState = None ]
];

documentationWarmUp // endDefinition;


(* All the vector databases of the search, and the snippet descriptions of the catalog's lines: a search would download
   what is missing, without asking *)
documentationInstalledQ // beginDefinition;

documentationInstalledQ[ KeyValuePattern @ {
    "VectorDatabases" -> { __String },
    "SnippetIndexes"  -> KeyValuePattern[ "Descriptions" -> _Integer ]
} ] := True;

documentationInstalledQ[ _ ] := False;

documentationInstalledQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpDocumentationContextQ*)

(* Whether a message of the window with this typed text gets a catalog: the warm-up has finished, the text is neither
   empty nor a slash command (OpenCode adds the block to a command's turn too, and after /compact the model would answer
   it in a turn of its own), and the window's sessions get the server (acpMCPServersParam) with the documentation_lookup
   tool. Cheap, and no front end calls (UI.wl's acpStartTurn calls it in the Send button). *)
acpDocumentationContextQ // beginDefinition;

acpDocumentationContextQ[ window_Association, text_String ] :=
    TrueQ @ $documentationState &&
        documentationTextQ @ text &&
        acpMCPServersParam @ window =!= { } &&
        KeyExistsQ[ toolState[ ][ "Tools" ], "DocumentationLookup" ];

acpDocumentationContextQ[ _, _ ] := False;

acpDocumentationContextQ // endDefinition;


documentationTextQ // beginDefinition;
documentationTextQ[ text_String ] := With[ { s = StringTrim @ text }, s =!= "" && ! StringStartsQ[ s, "/" ] ];
documentationTextQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpDocumentationContext*)

(* The catalog block of a message (see acpDocumentationContextQ), or None. Runs in the pump, but not while it interrupted
   a Chatbook evaluation (its catchTop and withChatState are Blocked to # & meanwhile, see chatbookEvaluationQ) or the
   drain (a tool call such as documentation_searcher may be searching the same vector databases). RelatedDocumentation
   gives "" when nothing is found, and a Failure when semantic search is unavailable. *)
acpDocumentationContext // beginDefinition;

acpDocumentationContext[ window_, text_ ] := Catch @ Module[ { seconds, lines },
    If[ ! acpDocumentationContextQ[ window, text ], Throw @ None ];
    If[ chatbookEvaluationQ[ ] || TrueQ @ $mcpDraining, acpLog[ "DocumentationSkipped", <| |> ]; Throw @ None ];
    { seconds, lines } = AbsoluteTiming @ RelatedDocumentation[
        text,
        "CatalogPrompt",
        $documentationItems,
        "PromptHeader" -> False
    ];
    acpLog[ "DocumentationContext", <|
        "Seconds" -> Round[ seconds, 0.001 ],
        "Lines"   -> If[ StringQ @ lines, Length @ StringSplit[ lines, "\n" ], None ]
    |> ];
    If[ StringQ @ lines && StringTrim @ lines =!= "", documentationBlock @ lines, None ]
];

acpDocumentationContext // endDefinition;


documentationBlock // beginDefinition;

documentationBlock[ lines_String ] := TemplateApply[
    $documentationTemplate,
    <|
        "Server"             -> $acpMCPServerName,
        "SearchTool"         -> If[ KeyExistsQ[ toolState[ ][ "Tools" ], "DocumentationSearcher" ],
                                    ", or find others with its documentation_searcher tool",
                                    ""
                                ],
        "FunctionRepository" -> functionRepositoryInstructions @ lines,
        "Lines"              -> StringTrim @ lines
    |>
];

documentationBlock // endDefinition;


(* A catalog that lists a Function Repository function asks for the base prompt's Function Repository instructions
   (RelatedDocumentation's needsBasePrompt["FunctionRepositoryIntegration"], which the window's search doesn't collect).
   A Notebook Assistant chat adds them only for the models whose "EnabledBasePrompts" turn them on (Settings.wl); the
   window doesn't know the agent's model, so the block gets the integration and call syntax texts for every model, but
   not FunctionRepositoryPreference. The catalog shows these URIs in their short form (RelatedDocumentation.wl's
   $shortURIPrefixes). *)
functionRepositoryInstructions // beginDefinition;

functionRepositoryInstructions[ lines_String ] := If[ StringContainsQ[ lines, "resource:function/" ],
    "\n\n" <> $basePromptComponents[ "FunctionRepositoryIntegration" ] <>
        "\n" <> $basePromptComponents[ "FunctionRepositoryFunctionSyntax" ],
    ""
];

functionRepositoryInstructions // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*OpenCode Permissions*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*acpMCPToolPermissions*)

(* "ask" rules for the tools that OpenCode asks the user about ($acpMCPAskTools: the evaluator), for Chatbook's inline
   OpenCode config (Agents.wl). OpenCode checks the permission <server>_<tool> before it calls an MCP tool, with the
   characters outside [a-zA-Z0-9_-] replaced by "_", e.g. "WolframFrontend_wolfram_language_evaluator"; for MCP tools
   its default is "allow". *)
acpMCPToolPermissions // beginDefinition;

acpMCPToolPermissions[ ] := AssociationMap[
    "ask" &,
    openCodeActionName[ $acpMCPServerName, # ] & /@ $acpMCPAskTools
];

acpMCPToolPermissions // endDefinition;


openCodeActionName // beginDefinition;
openCodeActionName[ server_String, tool_String ] := openCodeName @ server <> "_" <> openCodeName @ tool;
openCodeActionName // endDefinition;

openCodeName // beginDefinition;
openCodeName[ name_String ] := StringReplace[ name, RegularExpression[ "[^a-zA-Z0-9_-]" ] -> "_" ];
openCodeName // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Housekeeping*)

(* Every second while the pump runs (it runs while the server does, acpMCPPendingQ): forgets revoked tokens, looks after
   the server (serverHousekeeping), and triggers the drain again for calls that have waited more than
   $mcpRetriggerDelay seconds since the last trigger with no drain running (a drain dropped by the front end, or one
   that an abort ended). Never in the server's handler. *)
mcpHousekeeping // beginDefinition;

mcpHousekeeping[ ] := (
    If[ $mcpTokens =!= <| |>, pruneTokens[ ] ];
    If[ AssociationQ @ $mcpServer, serverHousekeeping @ AbsoluteTime[ ] ];
    If[ waitingQ[ ] && ! TrueQ @ $mcpDraining && AbsoluteTime[ ] - $mcpLastKick > $mcpRetriggerDelay,
        acpMCPKick[ ]
    ];
    Null
);

mcpHousekeeping // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*serverHousekeeping*)

(* The server listens only while it is used: SocketListen accepts every connection before AgentTools can check its
   token, and the 15.0.1 kernel leaks file descriptors for each one (about 4 for a connection that the client closes),
   which are never given back. So the server is stopped (and started again by the next connect) once no connection has
   had a valid token for $mcpIdleStopDelay seconds; a start and a stop leak nothing (measured: 0 of 20 cycles). Every
   $mcpFdCheckInterval seconds the kernel's file descriptors are counted, and too many stop the server for the rest of
   the kernel session (fdLimitReachedQ). *)
serverHousekeeping // beginDefinition;

serverHousekeeping[ now_? NumberQ ] := Which[
    fdCheckDueQ @ now && fdLimitReachedQ[ ],
        acpMCPStopServer[ ],
    $mcpTokens =!= <| |>, (* the tokens that are left are valid (pruneTokens) *)
        $mcpIdleSince = None,
    ! NumberQ @ $mcpIdleSince,
        $mcpIdleSince = now,
    now - $mcpIdleSince >= $mcpIdleStopDelay,
        acpLog[ "MCPServerStopped", <| "Reason" -> "Idle" |> ];
        acpMCPStopServer[ ]
];

serverHousekeeping // endDefinition;


(* Whether the file descriptors are due to be counted (and notes the time) *)
fdCheckDueQ // beginDefinition;

fdCheckDueQ[ now_ ] := If[ now - $mcpLastFdCheck >= $mcpFdCheckInterval, $mcpLastFdCheck = now; True, False ];

fdCheckDueQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*fdLimitReachedQ*)

(* Whether the kernel holds too many file descriptors for the server: more than $mcpFdStopFraction of
   fileDescriptorLimit[]. Leaked descriptors are never given back, so the first time this is True it is logged
   ("MCPServerFdLimit") and the server stays off for the kernel session ($mcpFdLimitReached). Unknown (always False)
   where /proc/self/fd does not exist, e.g. on macOS and Windows. *)
fdLimitReachedQ // beginDefinition;

fdLimitReachedQ[ ] := Module[ { count, limit },
    count = kernelFileDescriptors[ ];
    If[ ! IntegerQ @ count, Return[ False, Module ] ];
    limit = fileDescriptorLimit[ ];
    If[ count <= $mcpFdStopFraction * limit, Return[ False, Module ] ];
    $mcpFdLimitReached = True;
    acpLog[ "MCPServerFdLimit", <| "FileDescriptors" -> count, "Limit" -> limit |> ];
    True
];

fdLimitReachedQ // endDefinition;


(* The number of the kernel's open file descriptors (Linux), or None *)
kernelFileDescriptors // beginDefinition;

kernelFileDescriptors[ ] := If[ $OperatingSystem === "Unix" && DirectoryQ[ "/proc/self/fd" ],
    Length @ FileNames[ "*", "/proc/self/fd" ],
    None
];

kernelFileDescriptors // endDefinition;


(* The kernel's soft limit of open files (/proc/self/limits), but at most select()'s FD_SETSIZE ($mcpFdSetSize) *)
fileDescriptorLimit // beginDefinition;

fileDescriptorLimit[ ] := With[ { soft = softFileLimit[ ] },
    If[ IntegerQ @ soft && soft > 0, Min[ soft, $mcpFdSetSize ], $mcpFdSetSize ]
];

fileDescriptorLimit // endDefinition;


softFileLimit // beginDefinition;

softFileLimit[ ] := With[ { limits = Quiet @ ReadString[ "/proc/self/limits" ] },
    If[ StringQ @ limits,
        First[ StringCases[ limits, "Max open files" ~~ Whitespace ~~ n: DigitCharacter.. :> FromDigits @ n, 1 ], None ],
        None
    ]
];

softFileLimit // endDefinition;

acpRegisterHousekeeping[ "ACPMCP", mcpHousekeeping, $mcpHousekeepingTicks ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
