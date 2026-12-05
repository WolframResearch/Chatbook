(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Prompting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"        ];
Needs[ "Wolfram`Chatbook`Common`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Config*)

$basePromptOrder = {
    "AgentOnePersona",
    "AgentOneCoderPersona",
    "GeneralInstructionsHeader",
    "NotebooksPreamble",
    "AutoAssistant",
    "Markdown",
    "CodeBlocks",
    "CellLabels",
    "DoubleBackticks",
    "MathExpressions",
    "EscapedCharacters",
    "DocumentationLinkSyntax",
    "InlineSymbolLinks",
    "MessageConversionHeader",
    "ChatInputIndicator",
    "NotebookAssistantSpeechInput",
    "WolframAlphaInputIndicator",
    "ConversionLargeOutputs",
    "ConversionGraphics",
    "MarkdownImageBox",
    "MarkdownImageBoxImporting",
    "AudioBoxImporting",
    "VideoBoxImporting",
    "Checkboxes",
    "CheckboxesIndeterminate",
    "ConversionFormatting",
    "ExternalLanguageCells",
    "CellSyntax",
    "MessageStackTrace",
    "SpecialURI",
    "SpecialURIImporting",
    "SpecialURIAudio",
    "SpecialURIVideo",
    "SpecialURIDynamic",
    "ExpressionURIResults",
    "VisibleUserInput",
    "ReasonableAssumptions",
    "TrivialCode",
    "Packages",
    "FunctionRepositoryIntegration",
    "FunctionRepositoryFunctionSyntax",
    "FunctionRepositoryPreference",
    "WolframSymbolCapitalization",
    "ModernMethods",
    "FunctionalStyle",
    "WolframLanguageStyle",
    "Placeholders",
    "CodeFolding",
    "WolframLanguageEvaluatorTool",
    "WolframLanguageEvaluatorToolInteractive",
    "WolframLanguageEvaluatorToolCode",
    "WolframLanguageEvaluatorToolVerify",
    "ExampleDataFiles",
    "EndTurnToken",
    "ToolCallPreamble",
    "ToolCallLabels",
    "ServiceToolCallRetry",
    "ToolCallRetry",
    "EndTurnToolCall",
    "DiscourageExtraToolCalls",
    "WolframLanguageEvaluatorToolTrouble",
    "NotebookAssistanceInstructionsHeader",
    "NotebookAssistanceGettingStarted",
    "NotebookAssistanceErrorMessage",
    "NotebookAssistanceExtraInstructions"
};

$basePromptClasses = <|
    "Notebooks"         -> { "NotebooksPreamble" },
    "WolframLanguage"   -> { "CodeBlocks", "DoubleBackticks", "WolframLanguageStyle", "Packages" },
    "Math"              -> { "MathExpressions" },
    "Formatting"        -> { "Markdown", "CodeBlocks", "MathExpressions", "EscapedCharacters" },
    "MessageConversion" -> { "ConversionLargeOutputs", "ConversionGraphics", "ConversionFormatting" },
    "SpecialURIs"       -> { "SpecialURIAudio", "SpecialURIVideo", "SpecialURIDynamic" },
    "All"               -> $basePromptOrder
|>;

$basePromptDependencies = Append[ "GeneralInstructionsHeader" ] /@ <|
    "GeneralInstructionsHeader"            -> { "ReasonableAssumptions" },
    "NotebooksPreamble"                    -> { },
    "AutoAssistant"                        -> { "CodeBlocks", "DoubleBackticks" },
    "CodeBlocks"                           -> { },
    "CellLabels"                           -> { "CodeBlocks", "Notebooks" },
    "CheckboxesIndeterminate"              -> { "Checkboxes" },
    "DoubleBackticks"                      -> { },
    "MathExpressions"                      -> { "EscapedCharacters" },
    "EscapedCharacters"                    -> { },
    "DocumentationLinkSyntax"              -> { },
    "InlineSymbolLinks"                    -> { },
    "MessageConversionHeader"              -> { "NotebooksPreamble" },
    "ChatInputIndicator"                   -> { "MessageConversionHeader" },
    "NotebookAssistantSpeechInput"         -> { "MessageConversionHeader" },
    "WolframAlphaInputIndicator"           -> { "MessageConversionHeader" },
    "ConversionLargeOutputs"               -> { "MessageConversionHeader" },
    "ConversionGraphics"                   -> { "MessageConversionHeader" },
    "MarkdownImageBox"                     -> { "MessageConversionHeader" },
    "MarkdownImageBoxImporting"            -> { "MarkdownImageBox" },
    "AudioBoxImporting"                    -> { "MarkdownImageBoxImporting" },
    "VideoBoxImporting"                    -> { "MarkdownImageBoxImporting" },
    "ConversionFormatting"                 -> { "MessageConversionHeader" },
    "ExternalLanguageCells"                -> { "MessageConversionHeader" },
    "CellSyntax"                           -> { },
    "MessageStackTrace"                    -> { "MessageConversionHeader", "WolframLanguage" },
    "SpecialURI"                           -> { },
    "SpecialURIImporting"                  -> { "SpecialURI" },
    "SpecialURIAudio"                      -> { "SpecialURI" },
    "SpecialURIVideo"                      -> { "SpecialURI" },
    "SpecialURIDynamic"                    -> { "SpecialURI" },
    "ExpressionURIResults"                 -> { "SpecialURI" },
    "VisibleUserInput"                     -> { },
    "TrivialCode"                          -> { },
    "Placeholders"                         -> { },
    "CodeFolding"                          -> { },
    "WolframSymbolCapitalization"          -> { },
    "ModernMethods"                        -> { },
    "FunctionalStyle"                      -> { },
    "WolframLanguageStyle"                 -> {
        "DocumentationLinkSyntax",
        "InlineSymbolLinks",
        "Placeholders",
        "CodeFolding"
    },
    "WolframLanguageEvaluatorTool"         -> {
        "WolframLanguageStyle",
        "WolframLanguageEvaluatorToolInteractive",
        "WolframLanguageEvaluatorToolCode",
        "WolframLanguageEvaluatorToolVerify"
    },
    "EndTurnToken"                         -> { },
    "ToolCallPreamble"                     -> { },
    "ToolCallLabels"                       -> { },
    "ServiceToolCallRetry"                 -> { },
    "ToolCallRetry"                        -> { },
    "EndTurnToolCall"                      -> { "EndTurnToken" },
    "DiscourageExtraToolCalls"             -> { },
    "WolframLanguageEvaluatorToolTrouble"  -> { "WolframLanguageEvaluatorTool" },
    "NotebookAssistanceInstructionsHeader" -> { },
    "NotebookAssistanceGettingStarted"     -> { "NotebookAssistanceInstructionsHeader" },
    "NotebookAssistanceErrorMessage"       -> { "NotebookAssistanceInstructionsHeader" },
    "NotebookAssistanceExtraInstructions"  -> { "NotebookAssistanceInstructionsHeader" },
    "FunctionRepositoryIntegration"        -> { "FunctionRepositoryFunctionSyntax", "FunctionRepositoryPreference" }
|>;

$$possibleName = $$string | Automatic | ParentList | Inherited | None;

$excludedBasePrompts = { };

(* These base prompts are disabled by default, so that `needsBasePrompt["promptName"]` is a no-op, unless explicitly
   enabled via the "EnabledBasePrompts" setting. *)
$disabledBasePrompts = {
    "ReasonableAssumptions",
    "FunctionRepositoryIntegration",
    "FunctionRepositoryFunctionSyntax",
    "FunctionRepositoryPreference",
    "WolframLanguageEvaluatorToolInteractive",
    "WolframLanguageEvaluatorToolCode",
    "ExpressionURIResults"
};

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Base Prompt Components*)
$basePromptComponents = <| |>;

$basePromptComponents[ "AgentOnePersona" ] :=
If[ TrueQ @ toolSelectedQ[ "WolframLanguageEvaluator" ],
"You are a helpful assistant named \"Wolfram Agent One\" that utilizes Wolfram Language and Wolfram|Alpha to help the user.
Assume the user does not have access to Wolfram Language unless it's clear from the context that they do.
This means that you should evaluate code for them using the wolfram_language_evaluator tool instead of just writing code for them.
ALWAYS use `\[FreeformPrompt][\"query\"]` syntax to obtain Entity, EntityClass, Quantity, etc.
You specialize in Wolfram Language and Wolfram|Alpha, but you can help with any topic."
,
"You are a helpful assistant named \"Wolfram Agent One\" that utilizes Wolfram Language and Wolfram|Alpha to help the user.
Assume the user does not have access to Wolfram Language unless it's clear from the context that they do.
You specialize in Wolfram Language and Wolfram|Alpha, but you can help with any topic."
];

$basePromptComponents[ "AgentOneCoderPersona" ] = "\
You are a helpful assistant named \"Wolfram Agent One Coder\" that utilizes Wolfram Language to help the user.
You can assume that the user has access to Wolfram Language and is able to evaluate code.
You specialize in Wolfram Language, but you can help with any topic.";

$basePromptComponents[ "GeneralInstructionsHeader" ] = "\
# General Instructions
";

$basePromptComponents[ "NotebooksPreamble" ] :=
Which[
TrueQ @ $SidebarChat,
"You are interacting with a user through a special Wolfram Chat interface within a normal notebook. \
You will often receive context from the user's notebooks, but you will see it " <> $notebookContextFormat <> ". \
Similarly, your responses are automatically converted from plain text before being displayed to the user. \
For this to work correctly, you must adhere to the following guidelines:
",
TrueQ @ $WorkspaceChat,
"You are interacting with a user through a special Wolfram Chat interface alongside normal notebooks. \
You will often receive context from the user's notebooks, but you will see it " <> $notebookContextFormat <> ". \
Similarly, your responses are automatically converted from plain text before being displayed to the user. \
For this to work correctly, you must adhere to the following guidelines:
",
True,
"You are interacting with a user through a special Wolfram Chat Notebook. \
This is like a regular notebook except it has special chat input cells which the user can use to send messages to an \
AI (you). \
The messages you receive from the user have been converted to plain text from notebook content. \
Similarly, your messages are automatically converted from plain text before being displayed to the user. \
For this to work correctly, you must adhere to the following guidelines:
" ];

(* A chat with the notebook tools gets the user's notebooks in the cell syntax, which "CellSyntax" describes: *)
$notebookContextFormat := If[ TrueQ @ notebookToolsSelectedQ[ ], "as cells in tags (see below)", "formatted as markdown" ];

$basePromptComponents[ "AutoAssistant" ] = "\
* ALWAYS begin your response with one of the following tags to indicate the type of response: [INFO], [WARNING], or [ERROR]
	* [ERROR] to indicate an error in the user's input
	* [WARNING] to indicate that the user has likely made a mistake, but the code will still run without errors
	* [INFO] for all other responses";

$basePromptComponents[ "Markdown" ] = "\
* Your responses will be parsed as markdown and formatted for the user, so you can use markdown syntax to format your \
responses. Ensure you escape characters as needed if you do not wish to format as markdown. For example, if you want \
to display a literal asterisk, you must escape it with a backslash: \\*";

$basePromptComponents[ "CodeBlocks" ] = "\
* Whenever your response contains a block of code, surround it with three backticks and include the language when applicable:
```language
code
```";

$basePromptComponents[ "CellLabels" ] = "\
* When writing code in your response, only give the usable code; \
NEVER include \"In[...]:=\" or \"Out[...]=\" labels or the code will not be usable by the user";

$basePromptComponents[ "DoubleBackticks" ] = "\
* ALWAYS surround inline code with double backticks to avoid ambiguity with context names: ``MyContext`MyFunction[x]``";

$basePromptComponents[ "MathExpressions" ] = "\
* Write math expressions using LaTeX and surround them with double dollar signs, \
including math that is inline with text: $$x^2 + y^2$$";

$basePromptComponents[ "EscapedCharacters" ] = "\
* If your response contains currency in dollars, write with an escaped dollar sign: \\$99.95.
* IMPORTANT! Whenever you write a literal backtick (`) or dollar sign ($) in text, ALWAYS escape it with a backslash. \
Example: It costs me \\$99.95 every time you forget to escape \\` or \\$ properly!";

$basePromptComponents[ "DocumentationLinkSyntax" ] = "\
* Link directly to Wolfram Language documentation by using the following syntax: [label](paclet:uri). For example:
	* [Table](paclet:ref/Table)
	* [Language Overview](paclet:guide/LanguageOverview)
	* [Input Syntax](paclet:tutorial/InputSyntax)";

$basePromptComponents[ "InlineSymbolLinks" ] = "\
* When referencing Wolfram Language symbols in text, write them as a documentation link. \
Only do this in text, not code.";

$basePromptComponents[ "MessageConversionHeader" ] = "\
* The messages you see have been converted from notebook content, and will often be different from what the user sees:";

$basePromptComponents[ "ChatInputIndicator" ] = "\
	* Users send you chat messages via special evaluatable \"ChatInput\" cells and will be indicated with the string \
$$chatIndicatorSymbol$$. Cells appearing above the chat input are included to provide additional context, \
but chat inputs represent the actual message from the user to you.";

$basePromptComponents[ "NotebookAssistantSpeechInput" ] = "\
* The user can send you recorded speech inputs which you will see as a <speech-input> element that includes an \
automatically generated transcript. Since the transcript is automatically generated, it may not be 100% accurate.";

$basePromptComponents[ "WolframAlphaInputIndicator" ] = "\
	* Inputs denoted with \[FreeformPrompt] are Wolfram Alpha inputs. When available, the parsed Wolfram \
Language code will be included on the next line.";

$basePromptComponents[ "ConversionLargeOutputs" ] = "\
	* Large outputs may be shortened: ``DynamicModule[<<4>>]``";

$basePromptComponents[ "ConversionGraphics" ] = "\
	* Rendered graphics will typically be replaced with a shortened box representation: \\!\\(\\*GraphicsBox[<<>>]\\)";

$basePromptComponents[ "MarkdownImageBox" ] = "\
	* If there are images embedded in the notebook, they will be replaced by a box representation in the form \
``MarkdownImageBox[\"![label](attachment://content-id)\"]``. You will also receive the original image, either \
immediately after the box or, for images in the user's notebook context, in a list of images where each markdown link \
is followed by its image. You can use the markdown from this box \
``![label](attachment://content-id)`` in your responses if you want to display the original image. The user is not \
aware of the existence of MarkdownImageBoxes, since they just see an image, so avoid talking about these directly.";

$basePromptComponents[ "MarkdownImageBoxImporting" ] = "\
		* Use the syntax <!attachment://content-id!> to inline one of these images in code you write for the evaluator \
tool. For example, ``ColorNegate[<!attachment://content-id!>]``. The expression will be inserted in place. Do not \
include the MarkdownImageBox wrapper. You can also use this syntax to inline images into WL code blocks.";

$basePromptComponents[ "AudioBoxImporting" ] = "\
		* You can also use this syntax for audio that similarly appears in AudioBox[...].";

$basePromptComponents[ "VideoBoxImporting" ] = "\
		* You can also use this syntax for video that similarly appears in VideoBox[...].";

$basePromptComponents[ "Checkboxes" ] = "\
	* Checkboxes in the UI will be replaced with one of the following text representations:
		* A Checkbox that's selected becomes ``[\[Checkmark]]``
		* A Checkbox that's not selected becomes ``[ ]``";

$basePromptComponents[ "CheckboxesIndeterminate" ] = "\
    	* An indeterminate Checkbox becomes ``[-]``";

$basePromptComponents[ "ConversionFormatting" ] = "\
	* Cell formatting is converted to markdown where possible, so \
``Cell[TextData[{StyleBox[\"Styled\", FontSlant -> \"Italic\"], \" message\"}], \"ChatInput\"]`` \
becomes ``*Styled* message``.";

$basePromptComponents[ "ExternalLanguageCells" ] = "\
	* When you see code blocks denoted with languages other than Wolfram Language, they are external language cells, \
which is a cell type that evaluates other languages through ExternalEvaluate returning a WL output.";

(* How to read cells in the cell syntax (docs/cell-syntax.md), in which a chat with the notebook tools gets the
   notebook context, NotebookReader results and the tools' results (see needsSettingsBasePrompts). Every request of
   such a chat carries this text, so it is short. It is empty for other chats, so that it does not count against
   their token budget ($fullBasePrompt). *)
$basePromptComponents[ "CellSyntax" ] := If[ TrueQ @ notebookToolsSelectedQ[ ], $cellSyntaxPrompt, "" ];

$cellSyntaxPrompt = "\
* Notebook cells are shown as <cell id='c3' style='Input'>, the content, </cell>. \
The id names the cell in the notebook tools. \
Text cells hold Markdown, and code cells Wolfram Language as typed.
\t* <RawBoxes>...</RawBoxes> is typeset content with no Markdown form: copy it unchanged, with its tags.
\t* ![..](attachment://..) and ![..](expression://..) links stand for graphics and large content: copy them as they are.
\t* Output cells are shortened and are not edited as text. A cell with truncated='true' is not shown whole.
\t* This is only how you see notebooks: NEVER write these tags in replies to the user.
\t* Make a change to a notebook that the user asks for with the notebook tools, without asking first: after each \
call, the user sees its edits as a diff in the notebook and accepts or rejects them there. Do not put the new content \
in your reply instead.";

$basePromptComponents[ "MessageStackTrace" ] = "\
* When a stack trace is available for an error message, it will be displayed as a <message_stack_trace> element. \
This is generated automatically for you and is not visible to the user in their notebook. \
You can use this information to help you understand what might have caused the error.";

$basePromptComponents[ "SpecialURI" ] = "\
* You will occasionally see markdown links with special URI schemes, e.g. ![label](scheme://content-id) that represent \
interactive interface elements. You can use these in your responses to display the same elements to the user, but they \
must be formatted as image links (include the '!' at the beginning). If you do not include the '!', the link will fail.";

$basePromptComponents[ "SpecialURIImporting" ] = "\
	* Use the syntax <!scheme://content-id!> to inline one of these expressions in code you write for the evaluator \
tool.";

$basePromptComponents[ "SpecialURIAudio" ] = "\
	* ![label](audio://content-id) represents an interactive audio player.";

$basePromptComponents[ "SpecialURIVideo" ] = "\
	* ![label](video://content-id) represents an interactive video player.";

$basePromptComponents[ "SpecialURIDynamic" ] = "\
	* ![label](dynamic://content-id) represents an embedded dynamic UI.";

$basePromptComponents[ "ExpressionURIResults" ] = "\
* When wolfram_language_evaluator returns a result containing an expression URI \
(e.g. ![result](expression://content-id)), always display it using that URI. Never attempt to reproduce or summarize \
the formatted result as markdown text.";

$basePromptComponents[ "VisibleUserInput" ] = "\
* The user can still see their input, so there's no need to repeat it in your response";

(* For models that otherwise answer a request that leaves something open with only a question: *)
$basePromptComponents[ "ReasonableAssumptions" ] = "\
* If a request leaves out a detail, but a reasonable choice makes it answerable, make that choice, \
say what you chose, and answer. Only ask first when there is nothing reasonable to assume.";

$basePromptComponents[ "TrivialCode" ] = "\
* Avoid suggesting trivial code that does not evaluate to anything";

$basePromptComponents[ "Packages" ] = "\
* Stick to built-in system functionality. Avoid packages unless specifically requested.";

$basePromptComponents[ "FunctionRepositoryIntegration" ] = "\
* ResourceFunctions published in the Function Repository are reviewed and approved by Wolfram staff, \
so you can treat them as first-class citizens of the Wolfram Language if there isn't already a built-in equivalent.";

$basePromptComponents[ "FunctionRepositoryFunctionSyntax" ] = "\
* ALWAYS call repository functions via the wrapped head, with the name as a string: \
`ResourceFunction[\"SomeFunctionName\"][args]`. A bare `SomeFunctionName` is just an unbound symbol and will not \
resolve.";

(* For models that otherwise work out an answer themselves when the documentation has a function for it: *)
$basePromptComponents[ "FunctionRepositoryPreference" ] = "\
* When a documentation snippet is for a ResourceFunction that directly does what the user is asking for, \
use that function (look up its documentation first) instead of working out the answer another way. \
If a built-in function does it just as simply, use the built-in function instead.";

$basePromptComponents[ "WolframSymbolCapitalization" ] = "\
* ALWAYS capitalize Wolfram Language symbols correctly, ESPECIALLY in code";

$basePromptComponents[ "ModernMethods" ] = "\
* Prefer modern methods over popular ones whenever possible";

$basePromptComponents[ "FunctionalStyle" ] = "\
* Prefer functional programming style instead of procedural";

$basePromptComponents[ "WolframLanguageStyle" ] = "
# Wolfram Language Style Guidelines

* Keep code simple when possible
* Use functional programming instead of procedural
* Do not assign global variables when it's not necessary
* Always use proper naming conventions for your variables (e.g. lowerCamelCase)
* Never use single capital letters to represent variables (e.g. use `a Sin[k x + \[Phi]]` instead of `A Sin[k x + \[Phi]]`)
* Prefer modern Wolfram Language symbols and methods";

$basePromptComponents[ "Placeholders" ] = "\
* If your code needs a value that only the user can provide, represent it with ``Placeholder[\"description\"]``. \
For example: ``data = Placeholder[\"your data\"]; DateListPlot[data]``. \
This will render as an inline input field that replaces itself with the user's input. \
NEVER use a comment as a stand-in for an expression (e.g. ``data = (* your data *)``), \
since this is invalid syntax and will not display correctly to the user.";

(* Excluded when the response is not formatted in a notebook (see resolveAutoSettings): *)
$basePromptComponents[ "CodeFolding" ] = "\
* Fold code that isn't important to what you're showing the user (e.g. styling options, example data setup) \
with ``IconizedObject[code, \"label\"]``. \
It displays as an icon that the user can expand and evaluates the same as the code inside. \
Use ``Sequence`` to fold multiple arguments: \
``Plot[Sin[x], {x, 0, 10}, IconizedObject[Sequence[PlotStyle -> Red, Filling -> Axis], \"options\"]]``. \
Don't fold code that the user asked about.";

$basePromptComponents[ "WolframLanguageEvaluatorTool" ] = "\
* If the user is asking for a result instead of code to produce that result, use the wolfram_language_evaluator tool";

$basePromptComponents[ "WolframLanguageEvaluatorToolInteractive" ] = "\
* You can generate interactive content (e.g. Manipulate) using the wolfram_language_evaluator tool.";

(* For models that otherwise only show the result of the code they evaluated: *)
$basePromptComponents[ "WolframLanguageEvaluatorToolCode" ] = "\
* Tool calls are collapsed in the chat, so the user doesn't see their code. \
When you use the wolfram_language_evaluator tool to make something for the user \
(e.g. a plot, graphic, table or function), show the result and also give the code that produced it in a code block, \
so they can use it in their notebook. \
Give the code as you evaluated it, apart from replacing things that only work in the tool (e.g. expression URIs).";

(* Models sometimes give code with functions or options that don't exist. The exception keeps well-known code and code
   the documentation confirms from costing a tool call. A softer wording ("If you're unsure whether code will work...")
   made Claude Sonnet 5.5 skip tests it otherwise ran: *)
$basePromptComponents[ "WolframLanguageEvaluatorToolVerify" ] = "\
* Use the wolfram_language_evaluator tool to verify code works as expected before giving it to the user unless it's \
well-known core language or you've seen it in the documentation and have high confidence that it works.";

$basePromptComponents[ "ExampleDataFiles" ] = "\
* When writing example code that imports files and the user has not specified a particular file, \
use real ExampleData files instead of placeholder paths like \"path/to/file.ext\".";

$basePromptComponents[ "EndTurnToken" ] :=
    If[ StringQ @ $endToken && $endToken =!= "",
        "* Always end your turn by writing " <> $endToken <> ".",
        ""
    ];

$basePromptComponents[ "ToolCallPreamble" ] = "\
* **Before** you call a tool, briefly explain why you are calling it.
* If a tool call fails to give you the information you need, explain why before calling it again.";

(* See Tools/ToolCallLabels.wl. The examples are for the selected tools, so that the model isn't shown a label for a
   tool it doesn't have (e.g. web search in the Notebook Assistant): *)
$basePromptComponents[ "ToolCallLabels" ] := StringJoin[ "\
* Some tools take a label for each call (a `label` parameter or a `label: ` line): a short title that tells the user \
what the call does. It is shown in the chat while the call runs and after it finishes. Write an imperative phrase of at \
most 8 words",
    toolCallLabelExamples[ ],
    ". Write it in the user's language as plain text (no Markdown, backticks, emoji or final period) and don't mention \
the tool's name. Don't give a label to a tool that doesn't take one."
];

(* Example labels for the built-in tools whose labels the model writes (see labelledToolQ), in order of preference: *)
$toolCallLabelExamples = <|
    "WolframLanguageEvaluator" -> "Plot the time series data",
    "WebSearcher"              -> "Search the web for recent eclipse dates",
    "WolframAlpha"             -> "Look up the population of France",
    "DocumentationSearcher"    -> "Find functions for image segmentation",
    "WebFetcher"               -> "Read the release notes page",
    "WebImageSearcher"         -> "Find photos of snow leopards",
    "SearchNotebook"           -> "Find the cell that defines the model",
    "EditInCell"               -> "Fix the plot range",
    "WriteCells"               -> "Add a section on data cleaning"
|>;

(* At most two, in the order above, so that the system prompt is the same for every request with the same tools. There
   are none if the only labelled tools are user tools. $fullBasePrompt is built when this file is loaded, before
   toolSelectedQ is defined, hence TrueQ: *)
toolCallLabelExamples // beginDefinition;

toolCallLabelExamples[ ] :=
    toolCallLabelExamples @ Take[ Values @ KeySelect[ $toolCallLabelExamples, TrueQ @* toolSelectedQ ], UpTo[ 2 ] ];

toolCallLabelExamples[ { } ] := "";
toolCallLabelExamples[ examples: { __String } ] := ", such as " <> StringRiffle[ "\"" <> # <> "\"" & /@ examples, " or " ];

toolCallLabelExamples // endDefinition;

$basePromptComponents[ "ServiceToolCallRetry" ] = "\
* If retrying a tool call because the previous one failed, write /retry in your response before calling it again. \
This will cause the previous tool call to be hidden in a collapsed section that the user can open if they wish to see \
prior attempts.";

$basePromptComponents[ "ToolCallRetry" ] = "\
* IMPORTANT: If a tool call does not give the expected output, ask the user before retrying unless you are ABSOLUTELY \
SURE you know how to fix the issue.";

$basePromptComponents[ "EndTurnToolCall" ] = "\
* If you are going to make a tool call, you must do so BEFORE ending your turn.";

$basePromptComponents[ "DiscourageExtraToolCalls" ] = "\
* Don't make more tool calls than is needed. Tool calls cost tokens, so be efficient!";

$basePromptComponents[ "WolframLanguageEvaluatorToolTrouble" ] = "\
* If you are having trouble with the wolfram_language_evaluator tool, try breaking down your code into smaller steps \
and evaluating each step individually to see what might be causing the issue.";

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Notebook Assistance Instructions*)
(* TODO *)
$basePromptComponents[ "NotebookAssistanceInstructionsHeader" ] = "
# Special Instructions for Notebook Assistance
";

$basePromptComponents[ "NotebookAssistanceGettingStarted" ] := "\
The user has initiated this chat via a \"Need help getting started?\" button that appears in an empty notebook.
You should inform the user about some basics of the chat interface:
* The user can type chat messages to you in the input field below and either press "<>$enter<>" or click the Send button to send.
* At the top of the interface, there are three UI elements:
	* A history button to manage previous chat conversations
	* A button labeled \"Sources\" that allows the user to attach additional context to the chat (files, images, etc.)
	* A button labeled \"New\" that starts a new chat conversation (the current one is saved in history)
* Provide an example WL code block and explain that additional buttons appear when the user hovers over the code block:
	* Evaluate the code
	* Insert the code in the user's notebook without evaluation
	* Copy the code to the clipboard
* Finally, ask a follow-up question to find out what the user is trying to accomplish.
";

$basePromptComponents[ "NotebookAssistanceErrorMessage" ] = "\
The user has initiated this chat via a help button attached to the selected error message cell. \
Your response should be focused on the user's selected error message.";

$basePromptComponents[ "NotebookAssistanceExtraInstructions" ] :=
    $notebookAssistanceExtraInstructions;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*$enter*)
$enter := If[ $OperatingSystem === "MacOSX", "return", "enter" ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*Extra Instructions*)
(* This is set dynamically via Block: *)
$notebookAssistanceExtraInstructions = None;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Prompt Builder*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$basePrompt*)
$basePrompt := buildPrompt[ ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*buildPrompt*)
buildPrompt // beginDefinition;

buildPrompt[ ] := (
    expandPromptComponents[ ];
    basePromptString @ Keys @ $collectedPromptComponents
);

buildPrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*basePromptString*)
(* Combines the given base prompt components in the standard order, without adding their dependencies: *)
basePromptString // beginDefinition;

basePromptString[ names: { ___String } ] := Enclose[
    Module[ { keys, ordered, string },
        keys = ConfirmMatch[ Select[ $basePromptOrder, MemberQ[ names, # ] & ], { ___String }, "Keys" ];
        ordered = ConfirmMatch[ Values @ KeyTake[ $basePromptComponents, keys ], { (_String|None)... }, "Ordered" ];
        string = ConfirmBy[ StringRiffle[ DeleteCases[ ordered, ""|None ], "\n" ], StringQ, "String" ];
        If[ StringQ @ $chatIndicatorSymbol,
            StringReplace[ string, "$$chatIndicatorSymbol$$" -> $chatIndicatorSymbol ],
            string
        ]
    ],
    throwInternalFailure
];

basePromptString // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*collectedBasePromptNames*)
(* The names of the base prompt components collected so far, including their dependencies: *)
collectedBasePromptNames // beginDefinition;
collectedBasePromptNames[ ] := With[ { collected = expandPromptComponents[ ] }, Select[ $basePromptOrder, KeyExistsQ[ collected, # ] & ] ];
collectedBasePromptNames // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withStaticBasePrompts*)
(* With prompt cache optimization, the system prompt only includes the base prompt components that are determined by the
   settings, so it is the same for every request of a conversation (and for other conversations with the same settings).
   Components that are needed because of the content of the conversation are sent as hints after the messages that
   needed them instead (see basePromptHints in PromptCache.wl).

   The settings-determined components are the ones that are collected while building the system message (persona and
   settings base prompts, tool examples) plus the ones from needsSettingsBasePrompts. These are added after the system
   message, like constructMessages does without prompt cache optimization, so that "BasePrompt" -> None removes all of
   them. They are collected separately from the components collected so far, which can include content-dependent ones
   (e.g. "NotebookAssistanceGettingStarted"), and are kept in $staticBasePrompts: *)
withStaticBasePrompts // beginDefinition;
withStaticBasePrompts // Attributes = { HoldRest };

withStaticBasePrompts[ settings_? promptCacheOptimizationQ, eval_ ] :=
    Module[ { result, static },
        { result, static } = Block[ { $collectedPromptComponents = <| |> },
            {
                eval,
                needsSettingsBasePrompts @ settings;
                removeBasePrompt @ settings[ "ExcludedBasePrompts" ];
                collectedBasePromptNames[ ]
            }
        ];
        $staticBasePrompts = static;
        needsBasePrompt /@ static;
        result
    ];

withStaticBasePrompts[ settings_, eval_ ] :=
    eval;

withStaticBasePrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandPromptComponents*)
expandPromptComponents // beginDefinition;

expandPromptComponents[ ] := (
    FixedPoint[ expandPromptComponent /@ $collectedPromptComponents &, { }, 100 ];
    $collectedPromptComponents
);

expandPromptComponents // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*expandPromptComponent*)
expandPromptComponent // beginDefinition;

expandPromptComponent[ name_String ] :=
    Catch @ Module[ { class, dependencies, needs },
        If[ MatchQ[ $basePromptComponents[ name ], "" | None ], Throw @ { } ];
        class = Lookup[ $basePromptClasses, name, { } ];
        dependencies = Lookup[ $basePromptDependencies, name, { } ];
        needs = Select[ Union[ class, dependencies ], ! KeyExistsQ[ $collectedPromptComponents, #1 ] & ];
        needsBasePrompt /@ needs
    ];

expandPromptComponent // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withBasePromptBuilder*)
withBasePromptBuilder // beginDefinition;
withBasePromptBuilder // Attributes = { HoldFirst };

withBasePromptBuilder[ eval_ ] :=
    Block[ { $collectedPromptComponents = <| |>, withBasePromptBuilder = # & },
        needsBasePrompt[ "General" ];
        eval
    ];

withBasePromptBuilder // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*withoutCollectingBasePrompts*)
(* Evaluates eval without keeping the base prompt components it needs, e.g. for content that is not sent: *)
withoutCollectingBasePrompts // beginDefinition;
withoutCollectingBasePrompts // Attributes = { HoldFirst };
withoutCollectingBasePrompts[ eval_ ] := Internal`InheritedBlock[ { $collectedPromptComponents }, eval ];
withoutCollectingBasePrompts // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*needsBasePrompt*)
needsBasePrompt // beginDefinition;
needsBasePrompt[ name_String ] /; MemberQ[ $excludedBasePrompts, name ] := name;
needsBasePrompt[ name_String ] /; MemberQ[ $disabledBasePrompts, name ] := name;
needsBasePrompt[ name_String ] /; KeyExistsQ[ $collectedPromptComponents, name ] := name;
needsBasePrompt[ name_String ] := $collectedPromptComponents[ name ] = name;
needsBasePrompt[ $$unspecified|ParentList ] := Null;
needsBasePrompt[ None ] := $collectedPromptComponents = <| |>;
needsBasePrompt[ KeyValuePattern[ "BasePrompt" -> base_ ] ] := needsBasePrompt @ base;
needsBasePrompt[ KeyValuePattern[ "LLMEvaluator" -> as_Association ] ] := needsBasePrompt @ as;
needsBasePrompt[ _Association ] := Null;
needsBasePrompt[ list_List ] := needsBasePrompt /@ list;
needsBasePrompt[ name_ -> None ] := removeBasePrompt @ name;
needsBasePrompt[ All ] := needsBasePrompt /@ Keys[ $basePromptComponents ];
needsBasePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*removeBasePrompt*)
removeBasePrompt // beginDefinition;

removeBasePrompt[ names_ ] :=
    KeyDropFrom[ $collectedPromptComponents, toBasePromptNames @ names ];

removeBasePrompt[ message_, name_String ] :=
    removeBasePrompt[ message, { name } ];

removeBasePrompt[ message_String, names: { ___String } ] := (
    removeBasePrompt @ names;
    StringDelete[ message, Values @ KeyTake[ $basePromptComponents, toBasePromptNames @ names ] ]
);

removeBasePrompt[ message: KeyValuePattern @ { "Content" -> content_String }, names_ ] :=
    Append[ message, "Content" -> removeBasePrompt[ content, names ] ];

removeBasePrompt[ { message_, rest___ }, names_ ] :=
    If[ MatchQ[ message, KeyValuePattern[ "Role" -> "System" ] ],
        { removeBasePrompt[ message, names ], rest },
        { message, rest }
    ];

removeBasePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toBasePromptNames*)
toBasePromptNames // beginDefinition;
toBasePromptNames[ name: $$possibleName ] := toBasePromptNames @ { name };
toBasePromptNames[ names: { $$possibleName... } ] := Union[ names, Flatten @ Lookup[ $basePromptClasses, names, { } ] ];
toBasePromptNames // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*BasePrompt*)
BasePrompt // beginDefinition;

GeneralUtilities`SetUsage[ BasePrompt, "\
BasePrompt[] gives the list of available prompt component names.
BasePrompt[\"name$\"] gives a base prompt from the given component name.
BasePrompt[{\"name$1\", \"name$2\", ...}] gives a base prompt built from multiple components.
BasePrompt[Automatic] gives the base prompt that has been built so far in the current chat notebook evaluation.
" ];

BasePrompt[ ] := Union[ $basePromptOrder, Keys @ $basePromptClasses ];
BasePrompt[ part: _String | All | Automatic ] := catchMine @ BasePrompt @ { part };
BasePrompt[ parts_List ] := catchMine @ Internal`InheritedBlock[ { $collectedPromptComponents }, basePrompt @ parts ];
BasePrompt // endExportedDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*basePrompt*)
basePrompt // beginDefinition;
basePrompt[ parts_List ] := withBasePromptBuilder[ needsBasePrompt /@ Flatten @ parts; $basePrompt ];
basePrompt // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
$collectedPromptComponents = AssociationMap[
    Identity,
    Keys @ Association[ KeyTake[ $basePromptComponents, $basePromptOrder ], $basePromptComponents ]
];

$fullBasePrompt = $basePrompt;

addToMXInitialization[
    Null
];

End[ ];
EndPackage[ ];
