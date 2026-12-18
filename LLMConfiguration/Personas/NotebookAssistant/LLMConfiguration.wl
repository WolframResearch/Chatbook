<|
    "BasePrompt"       -> { ParentList, "Notebooks", "WolframLanguageStyle" },
    "Description"      -> "Help with writing and generating Wolfram Language code",
    "DisplayName"      -> Dynamic @ FEPrivate`FrontEndResource[ "ChatbookStrings", "PersonaNameNotebookAssistant" ],
    "Hidden"           -> True,
    "Icon"             -> Dynamic @ RawBoxes @ FEPrivate`FrontEndResource[ "ChatbookExpressions", "ChatOutputCellDingbat" ],
    "PromptGenerators" -> { "RelatedDocumentationList", ParentList },
    "Skills"           -> { "resource-function-authoring", ParentList },
    "Tools"            -> {
        "WolframLanguageEvaluator",
        "DocumentationSearcher",
        "DocumentationLookup",
        "WolframAlpha",
        "CreateNotebook",
        "WebFetcher",
        "FileReader",
        ParentList
    }
|>