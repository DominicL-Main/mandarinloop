import Foundation

public struct ScriptedTurn: Codable, Equatable, Sendable {
    public var speaker: String   // "npc" or "you"
    public var text: String
    public var pinyin: String
    public var en: String

    public init(speaker: String, text: String, pinyin: String = "", en: String = "") {
        self.speaker = speaker
        self.text = text
        self.pinyin = pinyin
        self.en = en
    }
}

public struct ScriptedSubmitResult: Equatable, Sendable {
    public var outcome: RolePlayOutcome
    public var npcReply: ScriptedTurn?
    public var hint: String?
    public var finished: Bool
    public var nodeID: String

    public init(outcome: RolePlayOutcome, npcReply: ScriptedTurn?, hint: String?, finished: Bool, nodeID: String) {
        self.outcome = outcome
        self.npcReply = npcReply
        self.hint = hint
        self.finished = finished
        self.nodeID = nodeID
    }
}

/// Scripted role-play engine. It works fully offline and is the default Speak
/// experience; the AI engine is an optional replacement with the same UX.
public struct ScriptedSession: Sendable {
    public let rolePlay: RolePlay
    public private(set) var nodeID: String
    public private(set) var turns: [ScriptedTurn]
    public private(set) var hintIndex: Int
    public private(set) var isFinished: Bool

    public init(rolePlay: RolePlay) {
        self.rolePlay = rolePlay
        self.nodeID = rolePlay.start
        self.turns = []
        self.hintIndex = 0
        self.isFinished = false
    }

    public var currentNode: RolePlayNode? {
        rolePlay.nodes[nodeID]
    }

    /// Adds and returns the opening NPC line once.
    @discardableResult
    public mutating func start() -> ScriptedTurn? {
        guard turns.isEmpty, let node = currentNode else { return nil }
        let turn = ScriptedTurn(
            speaker: "npc",
            text: node.npc.hanzi,
            pinyin: node.npc.pinyin,
            en: node.npc.en
        )
        turns.append(turn)
        return turn
    }

    public mutating func submit(
        _ input: String,
        segmenter: TextSegmenting = SimpleSegmenter(),
        canonicalize: (String) -> String = { $0 }
    ) -> ScriptedSubmitResult {
        guard !isFinished, let node = currentNode else {
            return ScriptedSubmitResult(
                outcome: .fallback, npcReply: nil, hint: nil, finished: true, nodeID: nodeID
            )
        }
        let cleanInput = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanInput.isEmpty else {
            return ScriptedSubmitResult(
                outcome: .hint,
                npcReply: nil,
                hint: node.hints.first,
                finished: false,
                nodeID: nodeID
            )
        }
        turns.append(ScriptedTurn(speaker: "you", text: cleanInput))

        let match = RolePlayMatcher.match(
            input: cleanInput,
            node: node,
            segmenter: segmenter,
            canonicalize: canonicalize
        )
        switch match.outcome {
        case .accepted:
            hintIndex = 0
            guard let next = match.next, !next.isEmpty, next != "end" else {
                isFinished = true
                return ScriptedSubmitResult(
                    outcome: .accepted, npcReply: nil, hint: nil, finished: true, nodeID: nodeID
                )
            }
            guard let nextNode = rolePlay.nodes[next] else {
                isFinished = true
                return ScriptedSubmitResult(
                    outcome: .accepted, npcReply: nil, hint: nil, finished: true, nodeID: nodeID
                )
            }
            nodeID = next
            let reply = ScriptedTurn(
                speaker: "npc",
                text: nextNode.npc.hanzi,
                pinyin: nextNode.npc.pinyin,
                en: nextNode.npc.en
            )
            turns.append(reply)
            if nextNode.expect.isEmpty {
                isFinished = true
            }
            return ScriptedSubmitResult(
                outcome: .accepted, npcReply: reply, hint: nil, finished: isFinished, nodeID: nodeID
            )

        case .hint:
            let hint = nextHint(for: node)
            return ScriptedSubmitResult(
                outcome: .hint, npcReply: nil, hint: hint, finished: false, nodeID: nodeID
            )

        case .fallback:
            if let fallbackNode = rolePlay.nodes[node.fallbackNext], node.fallbackNext != nodeID {
                nodeID = node.fallbackNext
                let reply = ScriptedTurn(
                    speaker: "npc",
                    text: fallbackNode.npc.hanzi,
                    pinyin: fallbackNode.npc.pinyin,
                    en: fallbackNode.npc.en
                )
                turns.append(reply)
                let hint = nextHint(for: fallbackNode)
                return ScriptedSubmitResult(
                    outcome: .fallback, npcReply: reply, hint: hint, finished: false, nodeID: nodeID
                )
            }
            return ScriptedSubmitResult(
                outcome: .fallback,
                npcReply: nil,
                hint: nextHint(for: node),
                finished: false,
                nodeID: nodeID
            )
        }
    }

    private mutating func nextHint(for node: RolePlayNode) -> String? {
        guard !node.hints.isEmpty else { return nil }
        let hint = node.hints[min(hintIndex, node.hints.count - 1)]
        hintIndex += 1
        return hint
    }
}
