(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Tools`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Specification*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Icon*)
$wolframLanguageEvaluatorIcon = chatbookIcon[ "ToolIconWolframLanguageEvaluator", False ];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Description*)
$separateKernelDescription = "\
Evaluate Wolfram Language code for the user in a separate kernel. ";

(* For "Method" -> "Session" (see sessionEvaluatorTool). When it's told that this is the user's kernel, gpt-6.2-sol wraps
   more of its code in Module and repeats that in its answer, so the last sentence says not to. Test other wordings on
   real requests (the pull request for #2170 lists the ones that were tried): *)
$sessionDescription = "\
Evaluate Wolfram Language code for the user in their kernel. \
Definitions that the user has evaluated are available. \
Use names for your own variables that the user's code doesn't use, instead of wrapping code in Module. ";


evaluatorDescription // beginDefinition;

evaluatorDescription[ kernelDescription_String ] := kernelDescription <> "\
The user does not automatically see the result. \
Do not ask permission to evaluate code. \
You must include the result in your response in order for them to see it. \
The evaluator supports interactive content such as Manipulate. \
You have read access to local files.
Parse natural language input with `\[FreeformPrompt][\"query\"]`, which is analogous to ctrl-= input in notebooks. \
Natural language input is parsed before evaluation, so it works like macro expansion. \
You should ALWAYS use this natural language input to obtain things like `Quantity`, `DateObject`, `Entity`, etc.
";

evaluatorDescription // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Spec*)
$defaultChatTools0[ "WolframLanguageEvaluator" ] = <|
    toolDefaultData[ "WolframLanguageEvaluator" ],
    "ShortName"          -> "wl",
    "Icon"               -> $wolframLanguageEvaluatorIcon,
    "CallIcon"           -> toolCallIconResource[ "WolframLanguageEvaluator" ],
    "Description"        -> evaluatorDescription @ $separateKernelDescription,
    "Enabled"            :> ! TrueQ @ $AutomaticAssistance,
    "FormattingFunction" -> sandboxFormatter,
    "Function"           -> sandboxEvaluate,
    "Origin"             -> "BuiltIn",
    "LabelFunction"      -> Automatic,
    "Parameters"         -> {
        "code" -> <|
            "Interpreter" -> "String",
            "Help"        -> "Wolfram Language code to evaluate",
            "Required"    -> True
        |>
    }
|>;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*sessionEvaluatorTool*)
sessionEvaluatorTool // beginDefinition;

(* The tool as it is given to the model. If the evaluator runs code in the user's session, as in the Notebook Assistant,
   its description says so. Only the description that the model sees changes, not the selected tools, since simpleToolQ
   compares those to $DefaultTools. Other tools, such as a user's own evaluator, are returned as they are: *)
sessionEvaluatorTool[ tool_ ] :=
    If[ useSessionQ[ ] && tool === $defaultChatTools[ "WolframLanguageEvaluator" ],
        $sessionEvaluatorTool,
        tool
    ];

sessionEvaluatorTool // endDefinition;

(* Creating an LLMTool takes a few milliseconds, so it's only created once: *)
$sessionEvaluatorTool := $sessionEvaluatorTool = Replace[
    $defaultChatTools[ "WolframLanguageEvaluator" ],
    $$llmToolH[ as_Association, opts___ ] :>
        LLMTool[ <| as, "Description" -> evaluatorDescription @ $sessionDescription |>, opts ]
];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Tool Function*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*wolframLanguageEvaluator*)
wolframLanguageEvaluator // beginDefinition;

wolframLanguageEvaluator[ code_String ] :=
    Block[ { $ChatNotebookEvaluation = True }, wolframLanguageEvaluator[ code, sandboxEvaluate @ code ] ];

wolframLanguageEvaluator[ code_, result_Association ] :=
    KeyTake[ result, { "Result", "String" } ];

wolframLanguageEvaluator // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
