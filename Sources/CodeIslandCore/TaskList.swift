import Foundation

/// One step of the agent's own checklist.
public struct AgentTask: Equatable {
    public var id: String
    public var subject: String
    /// The step said as something in progress ("Rodando os testes"), when the agent gives it.
    public var activeForm: String?
    public var status: String
    public var isDone: Bool { status == "completed" }
}

/// What the card shows of a checklist that still has work left.
public struct TaskProgress: Equatable {
    public let done: Int
    public let total: Int
    public let hasCurrent: Bool
    public let label: String
}

extension SessionSnapshot {
    /// Nil once every step is done: a finished checklist has nothing left to say.
    public var taskProgress: TaskProgress? {
        let done = tasks.filter(\.isDone).count
        guard done < tasks.count else { return nil }
        let current = tasks.first { $0.status == "in_progress" }
        guard let shown = current ?? tasks.first(where: { !$0.isDone }) else { return nil }
        return TaskProgress(done: done, total: tasks.count, hasCurrent: current != nil,
                            label: current?.activeForm ?? shown.subject)
    }

    /// Follows Claude Code's task tools from their finished calls.
    public mutating func applyTaskTool(_ event: HookEvent) {
        let input = event.toolInput ?? [:]
        switch event.toolName {
        case "TodoWrite":
            guard let todos = input["todos"] as? [[String: Any]] else { return }
            tasks = todos.enumerated().compactMap { index, todo in
                guard let subject = todo["content"] as? String else { return nil }
                return AgentTask(id: "\(index)", subject: subject, activeForm: todo["activeForm"] as? String,
                                 status: todo["status"] as? String ?? "pending")
            }
        case "TaskCreate":
            // The id only exists in the answer.
            guard let response = event.rawJSON["tool_response"] as? [String: Any],
                  let task = response["task"] as? [String: Any],
                  let id = task["id"] as? String,
                  let subject = input["subject"] as? String ?? task["subject"] as? String else { return }
            dropFinishedTasks()
            tasks.removeAll { $0.id == id }
            tasks.append(AgentTask(id: id, subject: subject, activeForm: input["activeForm"] as? String, status: "pending"))
        case "TaskUpdate":
            guard let id = input["taskId"] as? String, let index = tasks.firstIndex(where: { $0.id == id }) else { return }
            if let status = input["status"] as? String {
                if status == "deleted" {
                    tasks.remove(at: index)
                    return
                }
                tasks[index].status = status
            }
            if let subject = input["subject"] as? String { tasks[index].subject = subject }
            if let activeForm = input["activeForm"] as? String { tasks[index].activeForm = activeForm }
        default:
            break
        }
    }

    /// A new plan or a new prompt starts clean once the last checklist is complete.
    public mutating func dropFinishedTasks() {
        if !tasks.isEmpty, tasks.allSatisfy(\.isDone) { tasks = [] }
    }
}
