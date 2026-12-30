import Foundation

// MARK: - 自定义步骤
struct CustomStep: Identifiable, Codable {
    var id = UUID()
    var name: String
    var isRest: Bool
    var duration: Int       // 单次秒数 1~300
    var repeatCount: Int    // 次数，休息固定为 1

    var totalDuration: Int {
        max(1, duration) * (isRest ? 1 : max(1, repeatCount))
    }
}

// MARK: - 自定义组
struct CustomGroup: Identifiable, Codable {
    var id = UUID()
    var steps: [CustomStep]
}

// MARK: - 自定义方案
struct CustomPlan: Identifiable, Codable {
    var id = UUID()
    var name: String
    var loopCount: Int
    var groups: [CustomGroup]
    var groupRestBetweenGroups: [Int]   // 长度 = groups.count - 1
    var loopRestBetweenLoops: [Int]     // 长度 = loopCount - 1
    var createdAt: Date = Date()

    var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "??" {
            return "未命名方案"
        }
        return trimmed
    }

    var singleLoopDuration: Int {
        let stepsTime = groups.reduce(0) { partial, group in
            partial + group.steps.reduce(0) { $0 + $1.totalDuration }
        }
        let gNeeded = max(0, groups.count - 1)
        var gRestSum = 0
        for i in 0..<gNeeded {
            if i < groupRestBetweenGroups.count {
                gRestSum += min(300, max(1, groupRestBetweenGroups[i]))
            } else {
                gRestSum += 60
            }
        }
        return stepsTime + gRestSum
    }

    var totalDuration: Int {
        let loops = min(9, max(1, loopCount))
        let loopTime = singleLoopDuration * loops
        let lNeeded = max(0, loops - 1)
        var lRestSum = 0
        for i in 0..<lNeeded {
            if i < loopRestBetweenLoops.count {
                lRestSum += min(300, max(1, loopRestBetweenLoops[i]))
            } else {
                lRestSum += 60
            }
        }
        return loopTime + lRestSum
    }

    // 转换为统一 TrainingPlan 供计时页使用
    func toTrainingPlan() -> TrainingPlan {
        let mappedGroups = groups.enumerated().map { index, group in
            TrainingGroup(
                groupNumber: index + 1,
                steps: group.steps.map { step in
                    TrainingStep(
                        name: step.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            ? (step.isRest ? "休息" : "动作")
                            : step.name,
                        isRest: step.isRest,
                        singleDuration: min(300, max(1, step.duration)),
                        repeatCount: step.isRest ? 1 : max(1, step.repeatCount)
                    )
                }
            )
        }

        let firstGroupRest = groupRestBetweenGroups.first ?? 60
        let firstLoopRest = loopRestBetweenLoops.first ?? 60

        return TrainingPlan(
            stableId: "custom_\(id.uuidString)",
            name: displayName,
            summary: "自定义训练 · 每循环包含 \(groups.count) 组训练",
            groups: mappedGroups,
            defaultLoopCount: min(9, max(1, loopCount)),
            defaultGroupRestSeconds: firstGroupRest,
            defaultLoopRestSeconds: firstLoopRest
        )
    }

    func toPlanAdjustment() -> PlanAdjustment {
        let gNeeded = max(0, groups.count - 1)
        var gRests: [Int] = []
        for i in 0..<gNeeded {
            if i < groupRestBetweenGroups.count {
                gRests.append(min(300, max(1, groupRestBetweenGroups[i])))
            } else {
                gRests.append(60)
            }
        }

        let loops = min(9, max(1, loopCount))
        var lRests: [Int] = []
        for i in 0..<max(0, loops - 1) {
            if i < loopRestBetweenLoops.count {
                lRests.append(min(300, max(1, loopRestBetweenLoops[i])))
            } else {
                lRests.append(60)
            }
        }

        return PlanAdjustment(
            loopCount: loops,
            groupRestBetweenGroups: gRests,
            loopRestBetweenLoops: lRests
        )
    }

    // 同步休息数组长度
    mutating func syncRestArrays() {
        let gNeeded = max(0, groups.count - 1)
        if groupRestBetweenGroups.count < gNeeded {
            groupRestBetweenGroups.append(
                contentsOf: Array(repeating: 60, count: gNeeded - groupRestBetweenGroups.count)
            )
        } else if groupRestBetweenGroups.count > gNeeded {
            groupRestBetweenGroups = Array(groupRestBetweenGroups.prefix(gNeeded))
        }

        let lNeeded = max(0, loopCount - 1)
        if loopRestBetweenLoops.count < lNeeded {
            loopRestBetweenLoops.append(
                contentsOf: Array(repeating: 60, count: lNeeded - loopRestBetweenLoops.count)
            )
        } else if loopRestBetweenLoops.count > lNeeded {
            loopRestBetweenLoops = Array(loopRestBetweenLoops.prefix(lNeeded))
        }
    }

    static func makeNewDraft() -> CustomPlan {
        let defaultSteps = [
            CustomStep(name: "动作", isRest: false, duration: 30, repeatCount: 1),
            CustomStep(name: "休息", isRest: true, duration: 10, repeatCount: 1)
        ]
        var plan = CustomPlan(
            name: "",
            loopCount: 1,
            groups: [CustomGroup(steps: defaultSteps)],
            groupRestBetweenGroups: [],
            loopRestBetweenLoops: []
        )
        plan.syncRestArrays()
        return plan
    }
}

// MARK: - 本地保存
struct CustomPlanStorage {
    private static let key = "custom_training_plans_v1"

    static func loadAll() -> [CustomPlan] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CustomPlan].self, from: data)) ?? []
    }

    static func saveAll(_ plans: [CustomPlan]) {
        if let data = try? JSONEncoder().encode(plans) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
