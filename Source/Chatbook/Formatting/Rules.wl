(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Header*)
BeginPackage[ "Wolfram`Chatbook`Formatting`" ];
Begin[ "`Private`" ];

Needs[ "Wolfram`Chatbook`"           ];
Needs[ "Wolfram`Chatbook`Common`"    ];
Needs[ "Wolfram`Chatbook`CodeCheck`" ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Markdown Escapes*)
esc[ c_ ] := "\[EntityStart]" <> IntegerString @ FromDigits[ ToCharacterCode[ c, "UTF-8" ], 255 ] <> "\[EntityEnd]";

$mdEscapedCharacters = { "\\", "`", "$", "*", "_", "#", "|", "[", "]" };
$$mdEscapedCharacter = Alternatives @@ Map[ "\\"<># &, $mdEscapedCharacters ];

(* The start of embedded boxes (see escapeLinearSyntax) stays as it is: its "\(" isn't math, and its "\*" isn't an escape: *)
$boxesStart     = "\\!\\(\\*";
$boxesStartRule = esc @ $boxesStart -> $boxesStart;

$mdEscapeRules    = Prepend[ "\\" <> # -> esc @ # & /@ $mdEscapedCharacters, Reverse @ $boxesStartRule ];
$mdUnescapeRules  = Prepend[ esc @ # -> # & /@ $mdEscapedCharacters, $boxesStartRule ];
$texUnescapeRules = Prepend[ esc @ # -> "\\" <> # & /@ $mdEscapedCharacters, $boxesStartRule ];

(* Inline code keeps the backslash of \\, \[ and \] (as in "\\d" or \[Alpha]), since CommonMark has no escapes in code
   spans. The other escapes are removed: models often escape ` and $ in inline code too (e.g. `\$Failed`), and
   serialization currently escapes ` $ * _ # | in inline code (a known quirk, see "Inline code content is
   markdown-escaped when serialized" in Developer/FormatterHarness/QUIRKS.md), so removing them keeps round trips
   stable: *)
$codeUnescapeRules = Prepend[
    esc @ # -> If[ MemberQ[ { "\\", "[", "]" }, # ], "\\" <> #, # ] & /@ $mdEscapedCharacters,
    $boxesStartRule
];

(* Parts of the text that keep their raw text, including any escapes (see makeResultCell1): *)
$$rawTextToken = codeBlockCell | inlineToolCallCell | thoughtsOpener | thinkingOpener | speechCell;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Patterns*)
$$wsShortest = Shortest[ WhitespaceCharacter... ];
$$ws         = WhitespaceCharacter...;

(* Table rows and quote lines don't include the "\n" at the end of their line, so the text after a table or quote
   starts with its line break, as it does after the other blocks: *)
$$mdRow1  = $$wsShortest ~~ "|" ~~ Except[ "\n" ]... ~~ "|" ~~ $$wsShortest ~~ EndOfLine;
(* The same rows as Except[ "\n" ].. ~~ Repeated[ "|" ~~ Except[ "\n" ]..., { 2, Infinity } ] ~~ EndOfLine:
   a character, then at least two "|" before the end of the line. That pattern backtracks through the rest of the line
   at every position the split tries it (1.8 s for a 10 KB line without "|"). This one can't backtrack (40 ms): *)
$$mdRow2  = RegularExpression[ "[^\\n][^\\n|]*+\\|[^\\n|]*+\\|[^\\n]*+" ];
$$mdRow   = $$mdRow1 | $$mdRow2;
$$mdTable = $$mdRow ~~ ("\n" ~~ $$mdRow)..;

(* In a code fence, rows are only a table with a row of dashes under the first one, since code can have "|" in every line
   too, e.g. associations. The last item of that row can be only ":", since it may still be streaming. The rows below it
   only need one "|", so a row that streams is part of the table from its first "|" on. They can't backtrack, since $$mdRow
   matches most rows in two ways, and a match that fails would try them all (2^n for n rows): *)
$$mdDashes      = RegularExpression[ "[ \\t]*\\|?(?:[ \\t]*:?-+:?[ \\t]*\\|)+[ \\t]*+:?-*+:?[ \\t]*+" ];
$$mdFencedTable = $$mdRow ~~ "\n" ~~ $$mdDashes ~~ RegularExpression[ "(?:\\n\\s*+[^\\n|]*+\\|[^\\n]*+)*+\\s*+" ];

$$blockQuoteLine = StartOfLine ~~ ">" ~~ $$wsShortest ~~ Except[ "\n" ]..;
$$blockQuote     = Longest[ $$blockQuoteLine ~~ ("\n" ~~ $$blockQuoteLine)... ];

$$hyphenDelimiter     = Repeated[ "-", { 3, Infinity } ];
$$asteriskDelimiter   = Repeated[ "*", { 3, Infinity } ];
$$underscoreDelimiter = Repeated[ "_", { 3, Infinity } ];
$$delimiter           = StartOfLine ~~ ($$hyphenDelimiter|$$asteriskDelimiter|$$underscoreDelimiter) ~~ EndOfLine;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Parsing Rules*)

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*Named Patterns*)

(* The pieces of the rules below. Each one names the parts that the rules use (code, math, text, url, ...). Names in a
   pattern are replaced by their values when a rule is defined, but a condition's test and a right-hand side are held,
   so names there (like $$ws in the simple tool call rule) stay symbols in the rule. *)

(* Tool calls end with ENDRESULT or ENDRESULT(id), and can be written inside a code fence. The marker is case-sensitive
   even though the rules are used with IgnoreCase -> True, so that words like "sendResult" don't end a tool call: *)
$$toolCallEnd       = Longest[
    RegularExpression[ "(?-i:ENDRESULT)" ] ~~ (("(" ~~ (LetterCharacter|DigitCharacter).. ~~ ")") | "")
];
$$toolCall          = "TOOLCALL:" ~~ Shortest[ ___ ] ~~ ($$toolCallEnd|EndOfString);
$$eol               = " "... ~~ "\n";
$$cmd               = Repeated[ Except[ WhitespaceCharacter ], { 1, 80 } ];
$$simpleToolCommand = StartOfLine ~~ $$ws ~~ ("/" ~~ $$cmd) ~~ $$eol;
$$simpleToolCall    = Shortest[ $$simpleToolCommand ~~ ___ ~~ ($$toolCallEnd|EndOfString) ];
$$toolCallFence     = ("```" ~~ Except[ "\n" ]... ~~ (" "...) ~~ "\n") | "";

(* TODO:
    Maybe it would be simpler to use a regex here? The command string part would need to be dynamically generated.
    RegularExpression["(?m)^(\\/wl|\\/wa)\\n(((?!\\/).*\\n)*?)\\/exec$"] :> simpleToolCallCell["$1", "$2"]
*)

(* The opening tag of a think tag with attributes, e.g. <think type='summary' id='...'>: *)
$$thinkTagWithAttributes = "<think" ~~ attributes: $$thinkTagAttributes ~~ ">";

(* A code fence opens with ``` and takes the rest of its line as the language, so it can open in the middle of a
   line: *)
$$codeFenceOpen = Longest[ "```" ~~ language: Except[ "\n" ]... ] ~~ (" "...) ~~ "\n";
$$codeFenceBody = Shortest[ code__ ];

$$markdownImage = "![" ~~ alt: Shortest[ ___ ] ~~ "](" ~~ url: Shortest[ Except[ ")" ].. ] ~~ ")";

(* Bullets and headings take every newline before them: *)
$$newlinesBefore = ("\n"|StartOfString)..;
$$bulletLine     = $$newlinesBefore ~~ w: " "... ~~ ("* "|"- ") ~~ item: Longest[ Except[ "\n" ].. ];
$$headingLine    = $$newlinesBefore ~~ h: "#".. ~~ " " ~~ sec: Longest[ Except[ "\n" ].. ];

$$resourceFunctionLink = "[`ResourceFunction[" ~~ name: Except[ "[" ].. ~~ "]`](" ~~ Except[ ")" ].. ~~ ")";
$$codeLink             = "[`" ~~ label: Except[ "[" ].. ~~ "`](" ~~ url: Except[ ")" ].. ~~ ")";

(* A link whose label can have inline code next to other text (tested with mixedCodeLabelQ): *)
$$mixedCodeLink = link: ("[" ~~ label: Except[ "["|"]"|"\n" ].. ~~ "](" ~~ Except[ ")"|"\n" ].. ~~ ")");

(* The label of a hyperlink. Brackets in it are in pairs (e.g. `a[[1]]`), so a "[" in the text before a link doesn't start
   its label: *)
$$hyperlinkLabel = RegularExpression[ "(?:[^\\[\\]]++|\\[(?:[^\\[\\]]++|\\[[^\\[\\]]*+\\])*+\\])*+" ];

(* A code span in a link label. It ends with as many backticks as it starts with. A backtick inside of a name is a
   context mark, as in ``Developer`ToPackedArray``. (Not \w for the letters, since it matches Chinese text too.) *)
$$codeSpan = RegularExpression[ "(?<![A-Za-z0-9$`])(`+)(?!`)(.+?)(?<!`)\\1(?![A-Za-z0-9$]*`)" ];

(* Inline code and math, which are in both $textDataFormatRules and $stringFormatRules. autoCorrect rewrites ```x``` on
   one line as ``x``, and ````x```` as ```x```, so the triple backtick rules are for code in four backticks: *)
$$tripleBacktickCode = "```" ~~ code: Except[ "\n" ].. ~~ "```";
$$doubleBacktickCode = "``" ~~ code__ ~~ "``";
$$backtickName       = "`" ~~ code: Except[ WhitespaceCharacter ].. ~~ "`";
$$backtickCode       = "`" ~~ code: Except[ "`"|"\n" ].. ~~ "`";
(* Shortest, so the match ends at the next "$$". With a greedy math__, it ran to the end of the text and the rules'
   condition was tested at every "$$" back from there, so text with many inline $$...$$ spans was slow to format: *)
$$dollarDisplayMath  = "$$" ~~ Shortest[ math__ ] ~~ "$$";
$$parenMath          = "\\(" ~~ math__ ~~ "\\)";
$$bracketMath        = "\\[" ~~ math__ ~~ "\\]";
(* Text before a dollar sign and a digit isn't math, so that ranges like "$5-$10" are left as they are, unless there's a
   backslash in it (e.g. "$\\sim$10"): *)
$$dollarMath         = RegularExpression[ "\\$(?![^$\\\\]*\\$\\d)" ] ~~ math: Except[ "$" ].. ~~ "$";

(* The text between two markers of emphasis. It has no newline, and the marker character ends it, except in code and math
   (`other` has the marker characters that can also be in it). There is no space, no bracket that closes or opens
   something outside, and no "^" at its ends, so 2 * 3 * 4, [*a] + [*b] and 2*^3 + 4*^5 have no emphasis. A name with
   context marks (`Developer`ToPackedArray`) is one code span. This runs for every chunk, and can't backtrack: *)
emphasizedText[ marker_String, other_String: "" ] := RegularExpression @ StringJoin[
    "(?![\\s)\\]}^])(?:[^\\n`$\\\\", marker, "]++",
    "|``[^\\n]+?``|`(?:[A-Za-z$][A-Za-z0-9$]*`){2,}|`[^\\n`]+`|\\$\\$[^\\n]+?\\$\\$|\\\\\\([^\\n]+?\\\\\\)|[`$\\\\]",
    other,
    ")++(?<![\\s(\\[{^])"
];

(* Bold text can have single asterisks in it, so it can have italic text in it. The second asterisk of a pair doesn't start
   italic text, so bold text without its end is left as-is. An asterisk between a letter or digit and punctuation doesn't
   either, as in C*-algebra, x*, and 5*$x$. Underscores only mark emphasis at word boundaries, so names like
   `snake_case_name` are left as-is too: *)
$$boldItalic            = "***" ~~ text: emphasizedText[ "*" ] ~~ "***";
$$boldItalicUnderscores = WordBoundary ~~ "___" ~~ text: emphasizedText[ "_" ] ~~ "___" ~~ WordBoundary;
$$bold                  = "**" ~~ text: emphasizedText[ "*", "|\\*(?!\\*)" ] ~~ "**";
$$boldUnderscores       = WordBoundary ~~ "__" ~~ text: emphasizedText[ "_" ] ~~ "__" ~~ WordBoundary;
$$strikethrough         = "~~" ~~ text: emphasizedText[ "~" ] ~~ "~~";
$$italicStart           = RegularExpression[ "(?<!(?<!\\*)\\*)\\*(?!(?<=[A-Za-z0-9]\\*)[^\\w\\s])" ];
$$italic                = $$italicStart ~~ text: emphasizedText[ "*" ] ~~ "*";
$$italicUnderscores     = WordBoundary ~~ "_" ~~ text: emphasizedText[ "_" ] ~~ "_" ~~ WordBoundary;

$$emphasis = Alternatives[
    $$boldItalic, $$boldItalicUnderscores, $$bold, $$boldUnderscores, $$strikethrough, $$italic, $$italicUnderscores
];

(* An expression URI such as <!attachment://content-xxxxx!>: *)
$$contentURI = StringExpression[
    "<!",
    uri: (Repeated[ LetterCharacter, { 1, 20 } ] ~~ "://content-" ~~ Repeated[ LetterCharacter|DigitCharacter, 5 ]),
    "!>"
];

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$toolCallFormatRules*)

(* The rules for tool calls in $textDataFormatRules: *)
$toolCallFormatRules = {
    Longest[ $$toolCallFence ~~ tool: $$toolCall ] :> inlineToolCallCell @ tool,
    Longest[ $$toolCallFence ~~ tool: $$simpleToolCall ] /;
        ! StringStartsQ[ tool, $$ws ~~ "/retry" ~~ $$eol ] && simpleToolCallStringQ @ tool :> inlineToolCallCell @ tool,
    $$ws ~~ "/retry" ~~ (WhitespaceCharacter|EndOfString) :> $discardPreviousToolCall
};

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$textDataFormatRules*)

(* Display math written as \[...\], with whitespace (or the start or end of the text) around it. The brackets are
   markdown escapes, so at this point they are the placeholders esc[ "[" ] and esc[ "]" ] (4 characters each): *)
$$escapedDisplayMath = RegularExpression[ "(?s)(?<!\\S)" <> esc[ "[" ] <> ".+?" <> esc[ "]" ] <> "(?!\\S)" ];

(* The same in a text fragment, where it needs whitespace before it (see $stringFormatRules): *)
$$escapedDisplayMathInline = RegularExpression[ "(?s)(?<=\\s)" <> esc[ "[" ] <> ".+?" <> esc[ "]" ] <> "(?!\\S)" ];

(* StringSplit scans the text from left to right. The match that starts first wins, and of the rules that match at the
   same position, the first one in the list wins. This is why fences shield their content, a bullet beats "* * *", a
   table beats "> | a |", a bullet line that starts before "TOOLCALL:" swallows it, and "$$a\n\nb$$" stays one span.

   #      Rule                                       Token                       Notes
   1-5    think tags: with attributes, <think>,      thoughtsOpener,             Shortest, so the first closing tag wins
          <thinking>, then the unclosed forms        thinkingOpener (unclosed)   (no nesting); swallow fences
   6      <speech-input>...</speech-input>           speechCell
   7      escaped \[...\] between whitespace         mathCell                    only when the text has escapes
   8      code fence                                 codeBlockCell, tableCell    can open mid-line; closes at the next
                                                                                 ``` or the end; a body that is all
                                                                                 table becomes a table (it needs a row
                                                                                 of dashes); not when the body has a
                                                                                 tool call (then 9-10 match)
   9-11   TOOLCALL:, simple /cmd, /retry             inlineToolCallCell,         see $toolCallFormatRules;
                                                     $discardPreviousToolCall    simpleToolCallStringQ reads
                                                                                 ToolShortNames
   12     ![alt](url)                                imageCell
   13     bullet line                                bulletCell                  the indent is kept as is
   14     heading line                               sectionCell                 more than 6 "#" look like 6
   15     thematic break                             delimiterCell               the whole line, one unbroken run
   16     table                                      tableCell                   not anchored to the start of a line;
                                                                                 can start with blank lines
   17     block quote                                blockQuoteCell              as many lines as possible
   18     **text** and other emphasis                the same text               kept whole for $stringFormatRules, with
                                                                                 the code and math in it
   19-21  [`ResourceFunction[...]`](url),            inlineCodeCell,
          [text `code` text](url),                   the same text,              kept whole for $stringFormatRules
          [`label`](url)                             "[label](url)"
   22-25  ```code``` (one line), ``code``,           inlineCodeCell
          `name` (inlineSyntaxQ), `code`
   26-29  $$...$$, \(...\), \[...\],                 mathCell                    $$...$$ can span blank lines; \[...\]
          $...$ (probablyMathQ)                                                  is only reachable through &#92;

   Newlines that the rules take (the others stay in the text around them):
   bullet line, heading line   every "\n" before it, and makeResultCell0 gives { "\n", cell }
   /retry                      all whitespace before it
   table                       the blank lines before it
   block quote, thematic break none
   Then formatTextString turns a "\n\n" at either end of a text part into "\n", and joinAdjacentStrings adds " \n"
   before a cell and trims both ends. The whitespace between consecutive blocks becomes one "\n" (see spaceWorkBlocks). *)
$textDataFormatRules = {
    Shortest[ $$thinkTagWithAttributes ~~ thoughts___ ~~ "</think>" ] :> thoughtsOpener[ thoughts, attributes ],
    Shortest[ "<think>"~~thoughts___~~"</think>" ] :> thoughtsOpener @ thoughts,
    Shortest[ "<thinking>"~~thoughts___~~"</thinking>" ] :> thoughtsOpener @ thoughts,
    Shortest[ $$thinkTagWithAttributes ~~ thoughts___ ~~ EndOfString ] :> thinkingOpener[ thoughts, attributes ],
    Shortest[ ("<think>"|"<thinking>")~~thoughts___~~EndOfString ] :> thinkingOpener @ thoughts,
    speech: Shortest[ "<speech-input>"~~__~~"</speech-input>" ] :> speechCell @ speech,
    math: $$escapedDisplayMath :> mathCell @ StringTake[ math, { 5, -5 } ],
    $$codeFenceOpen ~~ $$codeFenceBody ~~ ("```"|EndOfString) /; toolCallStringFreeQ @ code :>
        If[ StringMatchQ[ code, $$mdFencedTable ], tableCell @ code, codeBlockCell[ language, code ] ],
    Sequence @@ $toolCallFormatRules,
    $$markdownImage /; StringFreeQ[ alt, "["~~___~~"]("~~__~~")" ] :> imageCell[ alt, url ],
    $$bulletLine :> bulletCell[ w, item ],
    $$headingLine :> sectionCell[ StringLength @ h, sec ],
    $$delimiter :> delimiterCell[ ],
    table: $$mdTable :> tableCell @ table,
    quote: $$blockQuote :> blockQuoteCell @ quote,
    emphasis: $$emphasis :> emphasis,
    $$resourceFunctionLink :> inlineCodeCell[ "ResourceFunction[" <> name <> "]" ],
    $$mixedCodeLink /; mixedCodeLabelQ @ label :> link,
    $$codeLink :> "[" <> label <> "]("<>url<>")",
    $$tripleBacktickCode :> inlineCodeCell @ code,
    $$doubleBacktickCode /; StringFreeQ[ code, "``" ] :> inlineCodeCell @ code,
    $$backtickName /; inlineSyntaxQ @ code :> inlineCodeCell @ code,
    $$backtickCode :> inlineCodeCell @ code,
    $$dollarDisplayMath /; StringFreeQ[ math, "$$" ] :> mathCell @ math,
    $$parenMath /; StringFreeQ[ math, "\\)" ] :> mathCell @ math,
    $$bracketMath /; StringFreeQ[ math, "\\]" ] :> mathCell @ math,
    $$dollarMath /; probablyMathQ @ math :> mathCell @ math
};

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*mixedCodeLabelQ*)
mixedCodeLabelQ // beginDefinition;
mixedCodeLabelQ[ label_String ] := ! MatchQ[ StringDelete[ label, $$codeSpan ], label|"" ];
mixedCodeLabelQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$thoughtsFormatRules*)

(* Markdown in the contents of think tags is formatted, but anything that looks like a tool call or another think tag is
   left as plain text: *)
$$thoughtsExcludedRule = HoldPattern @ RuleDelayed[
    _,
    _thoughtsOpener | _thinkingOpener | _inlineToolCallCell | $discardPreviousToolCall
];

$thoughtsFormatRules = DeleteCases[ $textDataFormatRules, $$thoughtsExcludedRule ];

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolShortNameQ*)
toolShortNameQ // beginDefinition;
toolShortNameQ[ cmd_String ] := MatchQ[ $ChatHandlerData[ "ToolShortNames" ][ cmd ], _LLMTool ];
toolShortNameQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*simpleToolCallStringQ*)
simpleToolCallStringQ // beginDefinition;
simpleToolCallStringQ[ string_String ] := StringMatchQ[ string, $$simpleToolCall ] && simpleToolCallStringQ0 @ string;
simpleToolCallStringQ[ ___ ] := False;
simpleToolCallStringQ // endDefinition;

simpleToolCallStringQ0 // beginDefinition;
simpleToolCallStringQ0[ string_String ] /; StringContainsQ[ string, $$toolCallEnd ] := True;
simpleToolCallStringQ0[ string_String ] := MatchQ[
    StringCases[ string, StartOfString ~~ $$ws ~~ "/" ~~ cmd: $$cmd ~~ $$eol ~~ ___ :> cmd, 1 ],
    { _String? toolShortNameQ }
];
simpleToolCallStringQ0 // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*toolCallStringFreeQ*)
toolCallStringFreeQ // beginDefinition;
toolCallStringFreeQ[ string_String ] :=
    StringFreeQ[ string, "TOOLCALL:" ~~ ___ ~~ ($$toolCallEnd|EndOfString) ] &&
    ! simpleToolCallStringQ[ string ];
toolCallStringFreeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*$stringFormatRules*)

(* The inline rules, for each text part and for the text of list items, headings, quotes and table cells. The order
   works as in $textDataFormatRules: the first match wins, and then the first rule. *)
$stringFormatRules = {
    $$tripleBacktickCode :> makeResultCell @ inlineCodeCell @ code,
    $$boldItalic :> styleBox[ text, FontWeight -> Bold, FontSlant -> Italic ],
    $$boldItalicUnderscores :> styleBox[ text, FontWeight -> Bold, FontSlant -> Italic ],
    $$bold :> styleBox[ text, FontWeight -> Bold ],
    $$boldUnderscores :> styleBox[ text, FontWeight -> Bold ],
    $$strikethrough :> styleBox[ text, FontVariations -> { "StrikeThrough" -> True } ],
    $$doubleBacktickCode /; StringFreeQ[ code, "``" ] :> makeResultCell @ inlineCodeCell @ code,
    $$backtickName /; inlineSyntaxQ @ code :> makeResultCell @ inlineCodeCell @ code,
    $$backtickCode :> makeResultCell @ inlineCodeCell @ code,
    $$italic :> styleBox[ text, FontSlant -> Italic ],
    $$italicUnderscores :> styleBox[ text, FontSlant -> Italic ],
    $$dollarDisplayMath /; StringFreeQ[ math, "$$" ] :> makeResultCell @ mathCell @ math,
    $$parenMath /; StringFreeQ[ math, "\\)" ] :> makeResultCell @ mathCell @ math,
    $$bracketMath /; StringFreeQ[ math, "\\]" ] :> makeResultCell @ mathCell @ math,
    (* Escaped \[...\] in a list item, heading, table cell, ... (see $$escapedDisplayMath). The start of the text
       doesn't count as whitespace here, so that e.g. the label in [\[x\]](url) is not math: *)
    math: $$escapedDisplayMathInline :> makeResultCell @ mathCell @ StringTake[ math, { 5, -5 } ],
    $$dollarMath /; probablyMathQ @ math :> makeResultCell @ mathCell @ math,
    $$markdownImage /; StringFreeQ[ alt, "["~~___~~"]("~~__~~")" ] :> makeResultCell @ imageCell[ alt, url ],
    "[" ~~ label: $$hyperlinkLabel ~~ "](" ~~ url: Except[ ")" ].. ~~ ")" :> hyperlink[ label, url ],
    "\\textit{" ~~ text__ ~~ "}" /; StringFreeQ[ text, "{"|"}" ] :> styleBox[ text, FontSlant -> Italic ],
    "\\textbf{" ~~ text__ ~~ "}" /; StringFreeQ[ text, "{"|"}" ] :> styleBox[ text, FontWeight -> Bold ],
    "\[FreeformPrompt]" :> Cell @ BoxData @ TemplateBox[
        { $freeformPromptBox, "paclet:guide/KnowledgeRepresentationAndAccess#203374175" },
        "HyperlinkPaclet"
    ],
    $$contentURI :> image[ "", uri ]
};

(* styleBox and hyperlink format their text with formatTextString, which splits it with these same rules. Starting a
   StringSplit with a rule list from inside one of that list's right-hand sides is slow (about 8 ms each time for this
   list, with or without IgnoreCase), so formatTextString uses a copy whose right-hand sides are held until the split
   has finished. The patterns and conditions are unchanged, and the right-hand sides are evaluated in the same order: *)
SetAttributes[ deferredFormat, HoldAllComplete ];
$stringFormatRulesDeferred = Replace[ $stringFormatRules, (l_ :> r_) :> (l :> deferredFormat @ r), { 1 } ];

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Utilities*)

(* ::**************************************************************************************************************:: *)
(* ::Subsubsection::Closed:: *)
(*almostCertainlyWLCodeQ*)
almostCertainlyWLCodeQ // beginDefinition;

almostCertainlyWLCodeQ[ wl_String ] := almostCertainlyWLCodeQ[ wl, False ];

almostCertainlyWLCodeQ[ wl_String, inline_ ] := TrueQ @ Or[
    If[ TrueQ @ inline, StringContainsQ, StringStartsQ ][ wl, "\[FreeformPrompt]" ],
    (* A System name followed by [...] or by -> or :>. No System name contains "[", whitespace, "-" or ":", so the only
       candidate name is the text before the first of these, and systemNameQ is only called once the rest matches: *)
    StringMatchQ[
        wl,
        (name: Repeated[ Except[ "["|WhitespaceCharacter|"-"|":" ], { 1, 50 } ] ~~ Alternatives[
            "[" ~~ ___ ~~ "]",
            $$ws ~~ ("->"|":>") ~~ __
        ]) /; systemNameQ @ name
    ],
    TrueQ @ inline && StringMatchQ[ wl, "\"" ~~ ___ ~~ "\"" ]
];

almostCertainlyWLCodeQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*nameQ*)
nameQ[ "*"|"**" ] := False;
nameQ[ s_String? StringQ ] := StringFreeQ[ s, Verbatim[ "*" ] | Verbatim[ "@" ] ] && NameQ @ s;
nameQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*systemNameQ*)
systemNameQ // beginDefinition;
systemNameQ[ name_String? nameQ ] := Context @ name === "System`";
systemNameQ[ ___ ] := False;
systemNameQ // endDefinition;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*inlineSyntaxQ*)
inlineSyntaxQ[ s_String ] := ! StringStartsQ[ s, "`" ] && Internal`SymbolNameQ[ unescapeInlineMarkdown @ s<>"x", True ];
inlineSyntaxQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Subsection::Closed:: *)
(*probablyMathQ*)
probablyMathQ[ s_String ] := And[
    StringFreeQ[ s, "\n" ],
    StringLength @ s < 100,
    Or[ StringMatchQ[ s, (LetterCharacter|DigitCharacter|"("|")").. ],
        StringContainsQ[ s, "+" | "-" | "=" | "^" | ("\\" ~~ WordCharacter..) ]
    ]
];

probablyMathQ[ ___ ] := False;

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Package Footer*)
End[ ];
EndPackage[ ];
