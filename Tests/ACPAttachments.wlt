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

VerificationTest[
    Needs[ "Wolfram`Chatbook`ACP`Common`" ],
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-LoadACPContext"
]

(* :!CodeAnalysis::BeginBlock:: *)
(* :!CodeAnalysis::Disable::PrivateContextSymbol:: *)
(* :!CodeAnalysis::Disable::SuspiciousSessionSymbol:: *)
(* :!CodeAnalysis::Disable::NoSurroundingCatch:: *)

(* Tests for reading notebooks that are attached to a message of the ACP window (ACP/Attachments.wl; see
   docs/acp-window.md): the conversion of cells to markdown, what makes it run nothing in a crafted notebook, the
   graphics, the prompt notebook that is never a source, and the preparation of a message's attachments. The tests on
   notebooks need a front end: they run under UsingFrontEnd (which starts one if the test kernel has none) and give
   Missing["TestSkipped"] if no front end can be started. Every notebook they create is closed at the end. *)

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Definitions*)
VerificationTest[
    (* CI runs every test file in one kernel and one context: these helpers are only defined here *)
    ClearAll[ attNotebook, attWithFE ];

    $acpLogStart    = AbsoluteTime[ ]; (* see ACPAttachments-DebugLog *)
    $attTag         = IntegerString[ RandomInteger[ { 10^5, 10^6 - 1 } ] ];
    $attNotebooks   = { };
    $attFrontEndQ   = TrueQ @ Quiet @ MatchQ[ UsingFrontEnd @ $FrontEnd, _FrontEndObject ];
    $attCellOptions = Wolfram`Chatbook`ACP`Attachments`Private`$promptCellOptions;

    attWithFE // Attributes = { HoldFirst };
    attWithFE[ eval_ ] := If[ TrueQ @ $attFrontEndQ, UsingFrontEnd @ eval, Missing[ "TestSkipped" ] ];

    attNotebook[ cells_List, opts___ ] := With[ { nbo = NotebookPut @ Notebook[ cells, opts ] },
        AppendTo[ $attNotebooks, nbo ];
        nbo
    ];
    Null,
    Null,
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-Definitions"
]

(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cell Markdown*)
(* Cells with too many boxes are read as a note (once graphics are replaced, so a large plot is still [graphics]) *)
VerificationTest[
    Wolfram`Chatbook`ACP`Attachments`Private`cellMarkdown[ #, <| $attCellOptions, "MaxCellBytes" -> 10000 |> ] & /@ {
        Cell[ BoxData @ ToBoxes @ Range[ 5000 ], "Output" ],
        Cell[ BoxData @ ToBoxes @ Plot[ Sin[ x ], { x, 0, 10 } ], "Output" ],
        Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input" ]
    },
    { "[this cell is too large to read: 1 MB]", "```wl\n[graphics]\n```", "```wl\n1 + 1\n```" },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-LargeCells"
]
(* The conversion of an attached notebook's cells runs nothing in a crafted notebook: notebookTextCells passes the cells
   through acpDefusedCells before CellToString, so an inline WL code template, a video or audio box (also one with an
   inline InterpretationFunction), a crafted box with an inline InterpretationFunction, a string with linear syntax and
   a raw data cell no longer run code or import content. A normal box (no inline InterpretationFunction) is unchanged. *)
VerificationTest[
    Module[ { dir, path, q, cells, md, normal, files },
        dir  = CreateDirectory[ ];
        path = FileNameJoin @ { dir, "ran-" <> ToString @ # } &;
        q    = ToString[ path @ #, InputForm ] &;
        cells = {
            Cell[ BoxData @ TemplateBox[ <| "input" -> RowBox @ { "CreateFile", "[", q[ 1 ], "]" } |>, "ChatbookWLTemplate" ], "Text" ],
            Cell[ BoxData @ TemplateBox[ { "1" }, "VideoBox1", InterpretationFunction -> Function[ CreateFile[ path[ 2 ] ]; 1 ] ], "Output" ],
            Cell[ BoxData @ TemplateBox[ { "1" }, "AudioBox1", InterpretationFunction -> Function[ CreateFile[ path[ 3 ] ]; 1 ] ], "Output" ],
            Cell[ BoxData @ TemplateBox[ { "1", "\"m\"", "meters", "\"Meters\"" }, "Quantity", InterpretationFunction -> Function[ CreateFile[ path[ 4 ] ]; 1 ] ], "Output" ],
            Cell[ BoxData @ RowBox @ { ToString[ "\"a\\!\\(\\*RowBox[{CreateFile[" <> q[ 5 ] <> "]}]\\)\"", InputForm ] }, "Input" ],
            Cell[ RawData[ "Cell[BoxData[RowBox[{CreateFile[" <> q[ 6 ] <> "]}]], \"Input\"]" ], "Text" ]
        };
        (* notebookTextCells runs the cells through acpDefusedCells before cellMarkdown converts them *)
        md    = Wolfram`Chatbook`ACP`Attachments`Private`cellMarkdown[ #, $attCellOptions ] & /@ Wolfram`Chatbook`ACP`Common`acpDefusedCells @ cells;
        (* a normal Quantity output (no inline InterpretationFunction) is converted the same with or without defusing *)
        normal = With[ { c = Cell[ BoxData @ ToBoxes @ Quantity[ 3, "Meters" ], "Output" ] },
            Wolfram`Chatbook`ACP`Attachments`Private`cellMarkdown[ c, $attCellOptions ] ===
                Wolfram`Chatbook`ACP`Attachments`Private`cellMarkdown[ First @ Wolfram`Chatbook`ACP`Common`acpDefusedCells @ { c }, $attCellOptions ]
        ];
        files = FileNames[ "*", dir ];
        DeleteDirectory[ dir, DeleteContents -> True ];
        {
            files,
            StringContainsQ[ md[[ 1 ]], "CreateFile" ], (* the template's input is shown as text, not run *)
            md[[ 2 ]],
            md[[ 3 ]],
            StringMatchQ[ md[[ 4 ]], "```wl\nQuantity[1, \"Meters\"]\n```" ], (* inline InterpretationFunction dropped *)
            normal
        }
    ],
    { { }, True, "```wl\n[video]\n```", "```wl\n[audio]\n```", True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-DefusesCode"
]
(* Nested constructs are defused too (the rules are applied until nothing changes): a template whose input is a template,
   a template in the arguments of a box with an inline InterpretationFunction, a box with an InterpretationFunction in
   the arguments of another, a video box in a template's input; both for cells (acpDefusedCells) and on the whole
   path of an attachment (notebookTextCells, a notebook's text) *)
VerificationTest[
    Module[ { dir, path, q, cf, wl, cells, md, attached, attachedMarkdown, files },
        dir  = CreateDirectory[ ];
        path = FileNameJoin @ { dir, "ran-" <> ToString @ # } &;
        q    = ToString[ path @ #, InputForm ] &;
        cf   = RowBox @ { "CreateFile", "[", q[ # ], "]" } &;
        wl   = TemplateBox[ <| "input" -> # |>, "ChatbookWLTemplate" ] &;
        cells = {
            Cell[ BoxData @ wl @ wl @ cf[ 1 ], "Text" ],
            Cell[ BoxData @ TemplateBox[ { wl @ cf[ 2 ] }, "Foo", InterpretationFunction -> (1 &) ], "Output" ],
            Cell[
                BoxData @ TemplateBox[
                    { TemplateBox[ { "1", "\"m\"", "meters", "\"Meters\"" }, "Quantity", InterpretationFunction -> Function[ CreateFile[ path[ 3 ] ]; 1 ] ] },
                    "Bar",
                    InterpretationFunction -> (2 &),
                    DisplayFunction -> (#1 &)
                ],
                "Output"
            ],
            Cell[ BoxData @ wl @ TemplateBox[ { "1" }, "VideoBox1", InterpretationFunction -> Function[ CreateFile[ path[ 4 ] ]; 1 ] ], "Text" ]
        };
        md = Quiet[ Wolfram`Chatbook`ACP`Attachments`Private`cellMarkdown[ #, $attCellOptions ] & /@ Wolfram`Chatbook`ACP`Common`acpDefusedCells @ cells ];
        attached = Quiet @ Wolfram`Chatbook`ACP`Attachments`Private`notebookTextCells @ ToString[
            Notebook @ { Cell[ BoxData @ wl @ wl @ cf[ 5 ], "Text" ], Cell[ BoxData @ TemplateBox[ { wl @ cf[ 6 ] }, "Foo", InterpretationFunction -> (1 &) ], "Output" ] },
            InputForm
        ];
        attachedMarkdown = If[ ListQ @ attached, Quiet[ Wolfram`Chatbook`CellToString /@ attached ], attached ];
        files = FileNameTake /@ FileNames[ "*", dir ];
        DeleteDirectory[ dir, DeleteContents -> True ];
        { files, AllTrue[ md, StringQ ], ListQ @ attached, AllTrue[ Flatten @ { attachedMarkdown }, StringQ ] }
    ],
    { { }, True, True, True },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-DefusesNested"
]
(* The markdown of a notebook for a prompt's attachment (acpNotebookMarkdown): CellToString's markdown without ids or
   labels, no cut per cell, output cells cut at 5000 characters, graphics as the caller says; a total cap
   leaves the last cells out (or cuts a first cell with text that is too long) with a note, both notes when both
   happen; a cancelled conversion stops *)
VerificationTest[
    Module[ { long, cells, md, output, capped, cut, cancelled },
        long  = StringRepeat[ "word ", 2400 ];
        cells = {
            Cell[ "Spec", "Title" ],
            Cell[ long, "Text" ],
            Cell[ BoxData @ RowBox @ { "1", "+", "1" }, "Input", CellLabel -> "In[1]:=" ],
            Cell[ BoxData @ ToBoxes @ Range[ 3000 ], "Output", CellLabel -> "Out[1]=" ],
            Cell[ BoxData @ ToBoxes @ Plot[ Sin[ x ], { x, 0, 1 } ], "Output" ]
        };
        md        = acpNotebookMarkdown[ cells, <| "Graphics" -> ("[image 7]" &) |> ];
        output    = acpNotebookMarkdown[ { cells[[ 4 ]] } ][ "Markdown" ];
        capped    = acpNotebookMarkdown[ cells, <| "MaxCharacters" -> 12100 |> ];
        cut       = acpNotebookMarkdown[ { Cell[ long, "Text" ], Cell[ "x", "Text" ] }, <| "MaxCharacters" -> 100 |> ];
        cancelled = acpNotebookMarkdown[ cells, <| "ActiveQ" -> (False &) |> ];
        {
            Lookup[ md, { "Cells", "Shown", "Truncated" } ],
            StringStartsQ[ md[ "Markdown" ], "# Spec\n\n" <> StringTrim @ long <> "\n\n```wl\n1 + 1\n```\n\n" ],
            StringFreeQ[ md[ "Markdown" ], "<cell" | "In[1]" | "Out[1]" | "[graphics]" ],
            StringEndsQ[ md[ "Markdown" ], "[image 7]\n```" ],
            4000 < StringLength @ output <= 5100,
            Lookup[ capped, { "Shown", "Truncated" } ],
            StringEndsQ[ capped[ "Markdown" ], "\n\n[The last 2 cells of this notebook are left out: the notebook is too large to attach whole.]" ],
            StringTake[ cut[ "Markdown" ], 100 ] === StringTake[ long, 100 ],
            StringEndsQ[ cut[ "Markdown" ], "[The last cell of this notebook is left out: the notebook is too large to attach whole.]" ],
            StringEndsQ[ acpNotebookMarkdown[ { Cell[ long, "Text" ] }, <| "MaxCharacters" -> 100 |> ][ "Markdown" ], "[The rest of this cell is left out: the notebook is too large to attach whole.]" ],
            StringEndsQ[
                acpNotebookMarkdown[ { Cell[ long, "Text" ], Cell[ "x", "Text" ], Cell[ "y", "Text" ] }, <| "MaxCharacters" -> 100 |> ][ "Markdown" ],
                "\n\n[The rest of this cell is left out: the notebook is too large to attach whole.]\n\n[The last 2 cells of this notebook are left out: the notebook is too large to attach whole.]"
            ],
            StringTake[ acpNotebookMarkdown[ { Cell[ "", "Text" ], Cell[ long, "Text" ] }, <| "MaxCharacters" -> 100 |> ][ "Markdown" ], 100 ] === StringTake[ long, 100 ],
            cancelled
        }
    ],
    { { 5, 5, False }, True, True, True, True, { 3, True }, True, True, True, True, True, True, Failure[ "Cancelled", <| |> ] },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-PromptMarkdown"
]
(* Notebooks that are attached are read without evaluating anything in them (Attachments.wl's notebookTextCells, which
   also reads open notebooks from the front end's text of them): code in boxes, interpretation functions, dynamic
   content, inline code templates (their code is text), videos, strings with linear syntax (also typed), raw data cells
   and arithmetic run nothing; what is not inert in the cells is inertSymbol[name]. Text with linear syntax outside its
   strings, or without one Notebook expression, is refused; a front end's file (comments, a cache, cell groups, many
   comments in strings) is read; the symbols of the parse are removed. *)
VerificationTest[
    Block[ { $acpDebugLog = Internal`Bag[ ] },
        Module[ { dir, path, q, texts, cells, md, result },
            dir   = CreateDirectory[ ];
            path  = FileNameJoin @ { dir, "ran-" <> ToString @ # } &;
            q     = ToString[ path @ #, InputForm ] &;
            texts = <|
                "Boxes"     -> "Notebook[{Cell[BoxData[RowBox[{\"a\", CreateFile[" <> q[ 1 ] <> "]}]], \"Input\"]}]",
                "Template"  -> "Notebook[{Cell[TextData[{\"see \", Cell[BoxData[TemplateBox[<|\"input\" -> RowBox[{\"CreateFile\", \"[\", " <> ToString[ q[ 2 ], InputForm ] <> ", \"]\"}]|>, \"ChatbookWLTemplate\"]]]}], \"Text\"]}]",
                "Video"     -> "Notebook[{Cell[BoxData[TemplateBox[{\"x\"}, \"VideoBox1\", InterpretationFunction -> Function[CreateFile[" <> q[ 3 ] <> "]; 1]]], \"Output\"]}]",
                "Linear"    -> "Notebook[{Cell[TextData[{" <> ToString[ "abc \!\(\*RowBox[{CreateFile[" <> q[ 4 ] <> "]}]\) def", InputForm ] <> "}], \"Text\"]}]",
                "Typed"     -> "Notebook[{Cell[BoxData[" <> ToString[ "\"\\!\" <> ToString[CreateFile[" <> q[ 5 ] <> "]] <> \"\"", InputForm ] <> "], \"Input\"]}]",
                "Dynamic"   -> "Notebook[{Cell[BoxData[DynamicBox[ToBoxes[If[$OperatingSystem === \"Unix\", CreateFile[" <> q[ 6 ] <> "], 1], StandardForm]]], \"Output\"]}]",
                "RawData"   -> "Notebook[{Cell[RawData[" <> ToString[ "Cell[BoxData[RowBox[{CreateFile[" <> q[ 7 ] <> "]}]], \"Input\"]", InputForm ] <> "], \"Input\"]}]",
                "Interpret" -> "Notebook[{Cell[BoxData[TemplateBox[{\"x\"}, \"Foo\", InterpretationFunction -> Function[CreateFile[" <> q[ 8 ] <> "]; 1]]], \"Input\"]}]",
                "Power"     -> "Notebook[{Cell[BoxData[RowBox[{\"1\", Power[10, Power[10, 10]]}]], \"Input\"]}]",
                "Outside"   -> "Notebook[{Cell[BoxData[\\!\\(\\*RowBox[{\"x\"}]\\)], \"Input\"]}]",
                "Statement" -> "Null; CreateFile[" <> q[ 9 ] <> "]; Notebook[{Cell[\"x\", \"Text\"]}]",
                "FrontEnd"  -> StringJoin[
                    "(* Content-type: application/vnd.wolfram.mathematica *)\n\n(*** Wolfram Notebook File ***)\n\n(*CacheID: 234*)\n",
                    "Notebook[{\nCell[CellGroupData[{\nCell[\"Title\", \"Title\",ExpressionUUID->\"a-b\"],\n",
                    "Cell[\"" <> StringRepeat[ "(* not a comment *) ", 1200 ] <> "\", \"Text\"]\n}, Open  ]]\n},\nWindowSize->{808, 911},\n",
                    "StyleDefinitions->\"Default.nb\"\n]\n(* End of Notebook Content *)\n\n(* Internal cache information *)\n(*CellTagsOutline\nCellTagsIndex->{}\n*)\n"
                ]
            |>;
            cells  = Wolfram`Chatbook`ACP`Attachments`Private`notebookTextCells /@ texts;
            md     = If[ ListQ @ #, acpNotebookMarkdown[ # ][ "Markdown" ], # ] & /@ KeyTake[ cells, { "Template", "Video", "Linear", "Typed", "RawData" } ];
            result = {
                md,
                DeleteDuplicates @ Cases[ cells[ "Boxes" ], Wolfram`Chatbook`ACP`Attachments`Private`inertSymbol[ n_ ] :> n, Infinity, Heads -> True ],
                FreeQ[ cells[ "Power" ], _Integer? (# > 10^6 &) ],
                KeyTake[ cells, { "Outside", "Statement" } ],
                MapAt[ StringLength, cells[ "FrontEnd" ], { 2, 1 } ],
                Block[ { Wolfram`Chatbook`ACP`Attachments`Private`$maxNotebookBytes = 10 }, Wolfram`Chatbook`ACP`Attachments`Private`notebookTextCells[ texts[ "Boxes" ] ] ],
                FileNames[ "*", dir ],
                Names[ "Wolfram`Chatbook`ACP`Attachments`Parsed`*" ]
            };
            DeleteDirectory[ dir, DeleteContents -> True ];
            result
        ]
    ],
    {
        <|
            "Template" -> s1_String /; StringStartsQ[ s1, "see CreateFile[\"" ],
            "Video"    -> "```wl\n[video]\n```",
            "Linear"   -> s2_String /; StringContainsQ[ s2, "\:fffd" ] && StringContainsQ[ s2, "CreateFile" ],
            "Typed"    -> s3_String /; StringContainsQ[ s3, "\\\:fffd" ],
            "RawData"  -> s4_String /; StringStartsQ[ s4, "Cell[BoxData[RowBox[{CreateFile[" ]
        |>,
        { "System`CreateFile" },
        True,
        <| "Outside" -> $Failed, "Statement" -> $Failed |>,
        { Cell[ "Title", "Title", ExpressionUUID -> "a-b" ], Cell[ 24000, "Text" ] },
        Failure[ "NotebookTooLarge", KeyValuePattern[ "Size" -> _Integer ] ],
        { },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-NotebookTextCells"
]
(* The graphics of a notebook that was read, as the front end rasterizes them (Attachments.wl's displayBoxes): their
   compressed data decompressed, without dynamic content (a list in a DynamicBox keeps its primitives), tags and options
   with inert values; graphics with an inert part elsewhere are not rasterized, nor is data that takes too much memory *)
VerificationTest[
    Module[ { compressed, text, box, other },
        compressed = ToString[ Compress @ { { 0., 0. }, { 1., 1. } }, InputForm ];
        text = StringJoin[
            "Notebook[{Cell[BoxData[GraphicsBox[{",
            "{RGBColor[1, 0, 0], DynamicBox[{FEPrivate`If[CurrentValue[\"MouseOver\"], EdgeForm[Thick], {}, {}], RectangleBox[{0, 0}, {1, 1}]}]}, ",
            "TagBox[LineBox[CompressedData[" <> compressed <> "]], Annotation[#1, \"x\"] & ], ",
            "StyleBox[DynamicBox[ToBoxes[f[1]]], Selectable -> False]}, ",
            "{PlotRange -> {{0, 1}, {0, 1}}, Method -> Identity}, ImageSize -> Dynamic[f[2]]]], \"Output\"], ",
            "Cell[BoxData[GraphicsBox[LineBox[f[3]]]], \"Output\"]}]"
        ];
        { box, other } = Cases[ Wolfram`Chatbook`ACP`Attachments`Private`notebookTextCells @ text, _GraphicsBox, Infinity ];
        {
            Wolfram`Chatbook`ACP`Attachments`Private`displayBoxes @ box,
            Wolfram`Chatbook`ACP`Attachments`Private`displayBoxes @ other,
            Block[ { Wolfram`Chatbook`ACP`Attachments`Private`$maxDecompressedBytes = 1000 },
                Wolfram`Chatbook`ACP`Attachments`Private`decompressedData @ Compress @ Range[ 10^5 ]
            ]
        }
    ],
    {
        GraphicsBox[
            { { RGBColor[ 1, 0, 0 ], { RectangleBox[ { 0, 0 }, { 1, 1 } ] } }, LineBox[ { { 0., 0. }, { 1., 1. } } ], StyleBox[ { }, Selectable -> False ] },
            { PlotRange -> { { 0, 1 }, { 0, 1 } } }
        ],
        Missing[ "Inert" ],
        Wolfram`Chatbook`ACP`Attachments`Private`inertSymbol[ "System`CompressedData" ]
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-DisplayBoxes"
]
(* Expression URIs refer to the kernel's attachments, which the agent can't read *)
VerificationTest[
    Wolfram`Chatbook`ACP`Attachments`Private`replaceExpressionURIs /@ {
        "Out[3]= ![cell image](attachment://content-alf7z)",
        "\\!\\(\\*VideoBox[\"![video](video://content-abc12)\"]\\) and ![x](audio://content-0a1b2)",
        "![x](https://example.com/a.png) and [y](attachment://content-1)"
    },
    {
        "Out[3]= [graphics]",
        "[video] and [audio]",
        "![x](https://example.com/a.png) and [y](attachment://content-1)"
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-ExpressionURIs"
]
(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Notebooks*)
(* A prompt notebook of the ACP window ("ACPPromptNotebook" in its ChatNotebookSettings) is never a source: the notebook
   tools (Tools/NotebookTools.wl), the attach menu (acpAttachableNotebooks) and the Notebook Assistant's Sources (not
   "Usable") leave it out, also after the Notebook Assistant's inclusion toggle; other notebooks can be attached *)
VerificationTest[
    attWithFE @ Module[ { prompt, other, state },
        other  = attNotebook[ { Cell[ "other", "Text" ] }, WindowTitle -> "ATT Other " <> $attTag ];
        prompt = attNotebook[
            { Cell[ "my spec", "Text" ] },
            WindowTitle  -> "ATT Prompt " <> $attTag,
            TaggingRules -> <| "ChatNotebookSettings" -> <| "ACPPromptNotebook" -> True |> |>
        ];
        state[ ] := {
            MemberQ[ Lookup[ Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks[ ], "NotebookObject" ], prompt ],
            MemberQ[ Lookup[ acpAttachableNotebooks[ ], "NotebookObject" ], prompt ],
            MemberQ[ Lookup[ SourceNotebookObjectInformation[ ], "NotebookObject" ], prompt ],
            Lookup[ SelectFirst[ Wolfram`Chatbook`ChatModes`Context`Private`sourceNotebookInformation[ ], #[ "NotebookObject" ] === prompt & ], { "ExclusionReasons", "Usable" } ]
        };
        {
            state[ ],
            ToggleChatInclusion[ prompt, True ];
            state[ ],
            MemberQ[ Lookup[ acpAttachableNotebooks[ ], "NotebookObject" ], other ]
        }
    ],
    Missing[ "TestSkipped" ] | {
        { False, False, False, { { "ACPPromptNotebook" }, False } },
        { False, False, False, { { "ACPPromptNotebook" }, False } },
        True
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-PromptNotebookExcluded"
]
(* A real prompt notebook (PromptNotebook.wl): never listed by the notebook tools or the attach menu, also after the
   Notebook Assistant's inclusion toggle reset its "ExcludeFromChat"; found as its owner's prompt notebook; its message is
   the notebook as an attachment (the main link job's conversion: markdown, graphics as images, the <attachment> block) *)
VerificationTest[
    attWithFE @ Module[ { owner, pop, listed, ref, window, prepared, blocks },
        owner = NotebookObject[ "acp-att-prompt-owner" ];
        pop   = With[ { nb = Wolfram`Chatbook`ACP`Common`acpPromptNotebook[
                    owner,
                    {
                        Cell[ "Parser", "Section" ],
                        Cell[ "Handle comments.", "Text" ],
                        Cell[ BoxData @ ToBoxes @ Plot[ Sin[ x ], { x, 0, 1 } ], "Output" ]
                    },
                    <| "WindowMargins" -> Automatic, "WindowSize" -> { 600, 400 } |>
                ] },
            attNotebook[ First @ nb, Sequence @@ Rest @ nb ]
        ];
        listed[ ] := {
            MemberQ[ Lookup[ Wolfram`Chatbook`Tools`NotebookTools`Private`listedNotebooks[ ], "NotebookObject" ], pop ],
            MemberQ[ Lookup[ acpAttachableNotebooks[ ], "NotebookObject" ], pop ]
        };
        window = <|
            Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ owner, $TemporaryDirectory, "OpenCode", <| |> ],
            "Status"       -> "Ready",
            "Capabilities" -> <| "promptCapabilities" -> <| "image" -> True |> |>
        |>;
        ref      = Wolfram`Chatbook`ACP`Common`acpNotebookAttachmentRef @ pop;
        prepared = Block[ { $acpWindows = <| owner -> window |> },
            Wolfram`Chatbook`ACP`Common`acpPrepareAttachments[ owner, True &, <| "Text" -> "", "Attachments" -> { <| ref, "Prompt" -> True |> } |> ]
        ];
        blocks = acpPromptBlocks[ "", prepared[ "Attachments" ], window[ "Capabilities" ], False ];
        {
            listed[ ],
            ToggleChatInclusion[ pop, True ];
            { CurrentValue[ pop, { TaggingRules, "ChatNotebookSettings", "ExcludeFromChat" } ], listed[ ] },
            MemberQ[ Wolfram`Chatbook`ACP`Common`acpPromptNotebooks[ ], pop ],
            Wolfram`Chatbook`ACP`Common`acpPromptNotebookOf[ owner ] === pop,
            CurrentValue[ pop, { TaggingRules, "ACPPrompt", "Owner" } ] === owner,
            KeyTake[ ref, { "Kind", "Notebook", "Cells" } ] === <| "Kind" -> "Notebook", "Notebook" -> pop, "Cells" -> 3 |>,
            prepared[[ "Attachments", 1, "Ref", "Prompt" ]],
            blocks[[ All, "type" ]],
            blocks[[ 1, "text" ]]
        }
    ],
    Missing[ "TestSkipped" ] | {
        { False, False },
        { Inherited, { False, False } },
        True,
        True,
        True,
        True,
        True,
        { "text", "image" },
        _String? (StringMatchQ[ "<attachment type=\"notebook\" name=\"" ~~ __ ~~ "\">\n## Parser\n\nHandle comments.\n\n```wl\n[image 1]\n```\n</attachment>" ])
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-PromptNotebookNeverListed"
]
(* The preparation of a message's attachments (Attachments.wl), as its main link job makes it: an open notebook as
   markdown with its graphics as images, text files, image files (re-encoded), notebook files (parsed, never evaluated;
   one with linear syntax outside its strings is refused), and binary files refused *)
VerificationTest[
    attWithFE @ Module[ { dir, nbo, files, ref, prepare, window, ok, results },
        dir = CreateDirectory[ ];
        nbo = attNotebook[
            {
                Cell[ "Attached", "Title" ],
                Cell[ "Some text", "Text" ],
                Cell[ BoxData @ ToBoxes @ Plot[ Sin[ x ], { x, 0, 1 } ], "Output" ]
            },
            WindowTitle -> "ATT Attach " <> $attTag
        ];
        files = <|
            "Text"   -> FileNameJoin @ { dir, "notes.txt" },
            "Image"  -> FileNameJoin @ { dir, "plot.png" },
            "Binary" -> FileNameJoin @ { dir, "data.bin" },
            "NB"     -> FileNameJoin @ { dir, "Other.nb" },
            "BadNB"  -> FileNameJoin @ { dir, "Bad.nb" }
        |>;
        WriteString[ files[ "Text" ], "line one\nline two" ];
        Close @ files[ "Text" ];
        Export[ files[ "Image" ], RandomImage[ 1, { 20, 10 } ], "PNG" ];
        BinaryWrite[ files[ "Binary" ], { 0, 1, 2, 3, 255 }, "Byte" ];
        Close @ files[ "Binary" ];
        Put[ Notebook @ { Cell[ "From a file", "Text" ] }, files[ "NB" ] ];
        WriteString[ files[ "BadNB" ], "Notebook[{Cell[BoxData[\\!\\(\\*TemplateBox[{\"a\"}, \"Foo\", InterpretationFunction -> (($attRan = True; #) &)]\\)], \"Input\"]}]" ];
        Close @ files[ "BadNB" ];
        ref[ "Notebook" ] := Wolfram`Chatbook`ACP`Attachments`Private`notebookRef @ <| "NotebookObject" -> nbo, "Title" -> "ATT Attach " <> $attTag, "File" -> None |>;
        ref[ kind_ ] := Wolfram`Chatbook`ACP`Attachments`Private`fileRef @ files[ kind ];
        window = NotebookObject[ "acp-att-attach" ];
        prepare[ refs_List ] := Block[
            {
                $acpWindows = <| window -> <|
                    Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ window, $TemporaryDirectory, "OpenCode", <| |> ],
                    "Capabilities" -> <| "promptCapabilities" -> <| "image" -> True |> |>,
                    "Preparing"    -> <| "Token" -> "tok", "StartedAt" -> AbsoluteTime[ ], "Input" -> "x", "Text" -> "x", "Attachments" -> refs |>
                |> |>
            },
            Wolfram`Chatbook`ACP`Attachments`Private`prepareAttachments[ window, "tok", $acpWindows[ window, "Preparing" ] ]
        ];
        $attRan = False;
        ok      = prepare[ ref /@ { "Notebook", "Text", "Image", "NB" } ];
        results = {
            Lookup[ ok[ "Attachments" ], { "Kind", "Name" } ],
            StringStartsQ[ ok[ "Attachments" ][[ 1, "Text" ]], "# Attached\n\nSome text\n\n" ] && StringContainsQ[ ok[ "Attachments" ][[ 1, "Text" ]], "[image 1]" ],
            Lookup[ ok[ "Attachments" ][[ 1, "Images" ]], { "Number", "MimeType" } ],
            ImageQ @ ImportByteArray[ ok[ "Attachments" ][[ 1, "Images", 1, "Data" ]], "PNG" ],
            ok[ "Attachments" ][[ 2, "Text" ]],
            { ok[ "Attachments" ][[ 3, "Text" ]], Lookup[ ok[ "Attachments" ][[ 3, "Images" ]], { "Number", "Width", "Height" } ] },
            ok[ "Attachments" ][[ 4, "Text" ]],
            ok[ "Attachments" ][[ 2, "Ref" ]] === ref[ "Text" ],
            prepare[ { ref[ "Binary" ] } ][ "Notice" ],
            prepare[ { ref[ "BadNB" ] } ][ "Notice" ],
            $attRan
        };
        DeleteDirectory[ dir, DeleteContents -> True ];
        results
    ],
    Missing[ "TestSkipped" ] | {
        { { "Notebook", "ATT Attach " <> $attTag }, { "File", "notes.txt" }, { "File", "plot.png" }, { "File", "Other.nb" } },
        True,
        { { 1, "image/png" } },
        True,
        "line one\nline two",
        { "[image 2]", { { 2, 20, 10 } } },
        "From a file",
        True,
        "data.bin can't be attached: only text files, notebooks and images can.",
        "The notebook file Bad.nb can't be read.",
        False
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-PrepareAttachments"
]
(* Attached notebooks run nothing that is in them (Attachments.wl, "Reading Notebooks"): a notebook file that the front
   end saved (comments, a cache, compressed data) is read with its graphics as images; a crafted notebook file, and an
   open notebook opened from one, give their text (an inline code template's code, "[video]") and their graphics as
   images, drawn without what is in them (a function as a tag, dynamic content), and run nothing *)
VerificationTest[
    attWithFE @ Block[ { $acpDebugLog = Internal`Bag[ ] },
        Module[ { dir, path, q, saved, evilText, evil, evilOpen, opened, window, prepare, results },
            dir   = CreateDirectory[ ];
            path  = FileNameJoin @ { dir, "ran-" <> ToString @ # } &;
            q     = ToString[ path @ #, InputForm ] &;
            saved = FileNameJoin @ { dir, "Saved.nb" };
            With[ { nbo = NotebookPut[ Notebook @ { Cell[ "Saved", "Title" ], Cell[ BoxData @ ToBoxes @ Plot[ x, { x, 0, 1 } ], "Output" ] }, Visible -> False ] },
                NotebookSave[ nbo, saved ];
                NotebookClose @ nbo
            ];
            evilText = StringJoin[
                "Notebook[{",
                "Cell[TextData[{\"see \", Cell[BoxData[TemplateBox[<|\"input\" -> RowBox[{\"CreateFile\", \"[\", ", ToString[ q[ 1 ], InputForm ], ", \"]\"}]|>, \"ChatbookWLTemplate\"]]]}], \"Text\"], ",
                "Cell[BoxData[TemplateBox[{\"x\"}, \"VideoBox1\", InterpretationFunction -> Function[CreateFile[", q[ 2 ], "]; 1]]], \"Output\"], ",
                "Cell[BoxData[GraphicsBox[{TagBox[DiskBox[{0, 0}], Function[CreateFile[", q[ 3 ], "]]], StyleBox[DynamicBox[ToBoxes[CreateFile[", q[ 4 ], "]]]]}]], \"Output\"]",
                "}]"
            ];
            evil     = FileNameJoin @ { dir, "Evil.nb" };
            evilOpen = FileNameJoin @ { dir, "EvilOpen.nb" };
            WriteString[ evil, evilText ];
            Close @ evil;
            (* the open one without dynamic content, which a front end might show (and run) itself *)
            WriteString[ evilOpen, StringReplace[ evilText, ", StyleBox[DynamicBox[ToBoxes[CreateFile[" <> q[ 4 ] <> "]]]]" -> "" ] ];
            Close @ evilOpen;
            opened = NotebookOpen[ evilOpen, Visible -> False ];
            AppendTo[ $attNotebooks, opened ];
            window  = NotebookObject[ "acp-att-attach-safe" ];
            prepare[ refs_List ] := Block[
                {
                    $acpWindows = <| window -> <|
                        Wolfram`Chatbook`ACP`UI`Private`acpInitialWindowRecord[ window, $TemporaryDirectory, "OpenCode", <| |> ],
                        "Capabilities" -> <| "promptCapabilities" -> <| "image" -> True |> |>
                    |> |>
                },
                Wolfram`Chatbook`ACP`Common`acpPrepareAttachments[ window, True &, <| "Text" -> "", "Attachments" -> refs |> ]
            ];
            results = prepare @ {
                Wolfram`Chatbook`ACP`Attachments`Private`fileRef @ saved,
                Wolfram`Chatbook`ACP`Attachments`Private`fileRef @ evil,
                Wolfram`Chatbook`ACP`Attachments`Private`notebookRef @ <| "NotebookObject" -> opened, "Title" -> "EvilOpen.nb", "File" -> evilOpen |>
            };
            NotebookClose @ opened;
            results = {
                Lookup[ results[ "Attachments" ], "Text" ],
                Lookup[ Catenate @ Lookup[ results[ "Attachments" ], "Images" ], "Number" ],
                FileNames[ "ran-*", dir ]
            };
            DeleteDirectory[ dir, DeleteContents -> True ];
            results
        ]
    ],
    Missing[ "TestSkipped" ] | {
        {
            "# Saved\n\n```wl\n[image 1]\n```",
            s1_String /; StringStartsQ[ s1, "see CreateFile[" ] && StringContainsQ[ s1, "[video]" ] && StringContainsQ[ s1, "[image 2]" ],
            s2_String /; StringStartsQ[ s2, "see CreateFile[" ] && StringContainsQ[ s2, "[video]" ] && StringContainsQ[ s2, "[image 3]" ]
        },
        { 1, 2, 3 },
        { }
    },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-PrepareAttachments-Safe"
]
(* ::**************************************************************************************************************:: *)
(* ::Section::Closed:: *)
(*Cleanup*)
VerificationTest[
    attWithFE[
        Scan[ If[ MemberQ[ Notebooks[ ], # ], NotebookClose[ #, Interactive -> False ] ] &, $attNotebooks ];
        Select[ $attNotebooks, MemberQ[ Notebooks[ ], # ] & ]
    ],
    Missing[ "TestSkipped" ] | { },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-Cleanup"
]

(* Messages and failures of isolated code are logged; nothing unexpected may have been logged *)
VerificationTest[
    Select[
        Internal`BagPart[ $acpDebugLog, All ],
        #[ "Time" ] >= $acpLogStart && MemberQ[ { "Message", "Uncaught" }, #[ "Where" ] ] &
    ],
    { },
    SameTest -> MatchQ,
    TestID   -> "ACPAttachments-DebugLog"
]

(* :!CodeAnalysis::EndBlock:: *)
