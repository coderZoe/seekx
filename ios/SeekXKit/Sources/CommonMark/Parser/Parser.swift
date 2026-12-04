/// 扩展：给解析或者转网页加上新写法
public protocol Extension: Sendable {}

/// 给解析加上新的块、成对标记或者解析完之后的加工
public protocol ParserExtension: Extension {
    func extend(_ builder: Parser.Builder)
}

/// 解析完之后加工整棵树
public protocol PostProcessor: Sendable {
    func process(_ document: Node) -> Node
}

/// 把 Markdown 解析成语法树，照 commonmark-java 的 Parser
public final class Parser: Sendable {
    private let blockParserFactories: [BlockParserFactory]
    private let delimiterProcessors: [DelimiterProcessor]
    private let postProcessors: [PostProcessor]

    public init(extensions: [Extension] = []) {
        let builder = Builder()
        for case let parserExtension as ParserExtension in extensions {
            parserExtension.extend(builder)
        }
        // 扩展的块排在内置的前面先试
        blockParserFactories = builder.blockParserFactories + DocumentParser.coreFactories
        delimiterProcessors = builder.delimiterProcessors
        postProcessors = builder.postProcessors
    }

    public func parse(_ input: String) -> Node {
        let document = DocumentParser(blockParserFactories: blockParserFactories, delimiterProcessors: delimiterProcessors).parse(input)
        return postProcessors.reduce(document as Node) { node, processor in processor.process(node) }
    }

    /// 扩展往这里加自己的部分
    public final class Builder {
        fileprivate var blockParserFactories: [BlockParserFactory] = []
        fileprivate var delimiterProcessors: [DelimiterProcessor] = []
        fileprivate var postProcessors: [PostProcessor] = []

        public func customBlockParserFactory(_ factory: BlockParserFactory) {
            blockParserFactories.append(factory)
        }

        public func customDelimiterProcessor(_ processor: DelimiterProcessor) {
            delimiterProcessors.append(processor)
        }

        public func postProcessor(_ processor: PostProcessor) {
            postProcessors.append(processor)
        }
    }
}
