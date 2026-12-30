import Foundation

// MARK: - 单个计时动作/休息步骤
struct TrainingStep: Identifiable {
    let id = UUID()
    let name: String
    let isRest: Bool
    let singleDuration: Int
    let repeatCount: Int

    var totalDuration: Int {
        singleDuration * repeatCount
    }
}

// MARK: - 组
struct TrainingGroup: Identifiable {
    let id = UUID()
    let groupNumber: Int
    let steps: [TrainingStep]
}

// MARK: - 用户可保存的调整配置
struct PlanAdjustment: Codable {
    var loopCount: Int
    var groupRestBetweenGroups: [Int]   // 长度 = groups.count - 1，每两组之间独立
    var loopRestBetweenLoops: [Int]     // 长度 = loopCount - 1，每两循环之间独立
}

// MARK: - 训练方案
struct TrainingPlan: Identifiable {
    let id = UUID()
    let stableId: String
    let name: String
    let summary: String
    let groups: [TrainingGroup]
    let defaultLoopCount: Int
    let defaultGroupRestSeconds: Int
    let defaultLoopRestSeconds: Int
    var defaultGroupRestArray: [Int]? = nil

    // 默认单次循环时长（按 defaultAdjustment 计算，支持各组间休息不同）
    var singleLoopDuration: Int {
        singleLoopDuration(groupRests: defaultAdjustment.groupRestBetweenGroups)
    }

    // 按指定组间休息计算单次循环时长
    func singleLoopDuration(groupRests: [Int]) -> Int {
        let stepsTime = groups.reduce(0) { partial, group in
            partial + group.steps.reduce(0) { $0 + $1.totalDuration }
        }
        let betweenGroupRest = groupRests.prefix(max(0, groups.count - 1)).reduce(0, +)
        return stepsTime + betweenGroupRest
    }

    // 默认总时长
    func totalDuration(loopCount: Int) -> Int {
        let loops = max(1, loopCount)
        let loopTime = singleLoopDuration * loops
        let loopRest = max(0, loops - 1) * defaultLoopRestSeconds
        return loopTime + loopRest
    }

    // 按调整配置计算总时长
    func totalDuration(adjustment: PlanAdjustment) -> Int {
        let loops = max(1, adjustment.loopCount)
        let loopTime = singleLoopDuration(groupRests: adjustment.groupRestBetweenGroups) * loops
        let loopRest = adjustment.loopRestBetweenLoops.prefix(max(0, loops - 1)).reduce(0, +)
        return loopTime + loopRest
    }

    // 按调整配置展开扁平步骤
    func expandedSteps(adjustment: PlanAdjustment) -> [ExpandedStep] {
        let loops = max(1, adjustment.loopCount)
        var result: [ExpandedStep] = []

        for loopIndex in 1...loops {
            for (groupIndex, group) in groups.enumerated() {
                for step in group.steps {
                    result.append(
                        ExpandedStep(
                            name: step.name,
                            isRest: step.isRest,
                            duration: step.totalDuration,
                            loopNumber: loopIndex,
                            totalLoops: loops,
                            groupNumber: group.groupNumber
                        )
                    )
                }

                if groupIndex < groups.count - 1 {
                    let restSeconds: Int
                    if groupIndex < adjustment.groupRestBetweenGroups.count {
                        restSeconds = adjustment.groupRestBetweenGroups[groupIndex]
                    } else {
                        restSeconds = defaultGroupRestSeconds
                    }
                    result.append(
                        ExpandedStep(
                            name: "组间休息",
                            isRest: true,
                            duration: restSeconds,
                            loopNumber: loopIndex,
                            totalLoops: loops,
                            groupNumber: group.groupNumber
                        )
                    )
                }
            }

            if loopIndex < loops {
                let restIndex = loopIndex - 1
                let restSeconds: Int
                if restIndex < adjustment.loopRestBetweenLoops.count {
                    restSeconds = adjustment.loopRestBetweenLoops[restIndex]
                } else {
                    restSeconds = defaultLoopRestSeconds
                }
                if restSeconds > 0 {
                    result.append(
                        ExpandedStep(
                            name: "循环间休息",
                            isRest: true,
                            duration: restSeconds,
                            loopNumber: loopIndex,
                            totalLoops: loops,
                            groupNumber: 0
                        )
                    )
                }
            }
        }
        return result
    }

    // 默认配置
    var defaultAdjustment: PlanAdjustment {
        let groupCount = max(0, groups.count - 1)
        let groupRests: [Int]

        if let custom = defaultGroupRestArray, !custom.isEmpty {
            var arr = custom
            if arr.count < groupCount {
                arr.append(contentsOf: Array(repeating: defaultGroupRestSeconds, count: groupCount - arr.count))
            } else if arr.count > groupCount {
                arr = Array(arr.prefix(groupCount))
            }
            groupRests = arr
        } else {
            groupRests = Array(repeating: defaultGroupRestSeconds, count: groupCount)
        }

        let loopCount = max(1, defaultLoopCount)
        let loopRests = Array(repeating: defaultLoopRestSeconds, count: max(0, loopCount - 1))

        return PlanAdjustment(
            loopCount: loopCount,
            groupRestBetweenGroups: groupRests,
            loopRestBetweenLoops: loopRests
        )
    }
}

// MARK: - 展开后的计时步骤
struct ExpandedStep: Identifiable {
    let id = UUID()
    let name: String
    let isRest: Bool
    let duration: Int
    let loopNumber: Int
    let totalLoops: Int
    let groupNumber: Int
}

// MARK: - 本地保存管理
struct PlanStorage {
    private static let keyPrefix = "plan_adjustment_v2_"

    static func save(_ adjustment: PlanAdjustment, for stableId: String) {
        if let data = try? JSONEncoder().encode(adjustment) {
            UserDefaults.standard.set(data, forKey: keyPrefix + stableId)
        }
    }

    static func load(for stableId: String) -> PlanAdjustment? {
        guard let data = UserDefaults.standard.data(forKey: keyPrefix + stableId) else { return nil }
        return try? JSONDecoder().decode(PlanAdjustment.self, from: data)
    }

    static func remove(for stableId: String) {
        UserDefaults.standard.removeObject(forKey: keyPrefix + stableId)
    }

    static func hasAdjustment(for stableId: String) -> Bool {
        load(for: stableId) != nil
    }
}

// MARK: - 内置方案
struct BuiltInPlans {
    static let plan1: TrainingPlan = {
        let group1 = TrainingGroup(groupNumber: 1, steps: [
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 20, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 30, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 40, repeatCount: 1)
        ])

        let group2 = TrainingGroup(groupNumber: 2, steps: [
            TrainingStep(name: "引体锁定慢放1个", isRest: false, singleDuration: 8, repeatCount: 5),
            TrainingStep(name: "休息", isRest: true, singleDuration: 20, repeatCount: 1),
            TrainingStep(name: "高位锁定", isRest: false, singleDuration: 20, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 20, repeatCount: 1),
            TrainingStep(name: "引体锁定慢放1个", isRest: false, singleDuration: 8, repeatCount: 5),
            TrainingStep(name: "休息", isRest: true, singleDuration: 20, repeatCount: 1),
            TrainingStep(name: "高位锁定", isRest: false, singleDuration: 20, repeatCount: 1)
        ])

        let group3 = TrainingGroup(groupNumber: 3, steps: [
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 40, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 40, repeatCount: 1),
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 50, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 50, repeatCount: 1),
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 60, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 60, repeatCount: 1),
            TrainingStep(name: "悬挂", isRest: false, singleDuration: 60, repeatCount: 1)
        ])

        return TrainingPlan(
            stableId: "plan_hang",
            name: "悬吊训练",
            summary: "每循环包含 3 组训练，包含悬挂、引体锁定慢放与高位锁定",
            groups: [group1, group2, group3],
            defaultLoopCount: 1,
            defaultGroupRestSeconds: 60,
            defaultLoopRestSeconds: 60
        )
    }()

    static let plan2: TrainingPlan = {
        let steps: [TrainingStep] = [
            TrainingStep(name: "40mm指力悬挂", isRest: false, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 3, repeatCount: 1),
            TrainingStep(name: "30mm指力悬挂", isRest: false, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 3, repeatCount: 1),
            TrainingStep(name: "25mm指力悬挂", isRest: false, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 3, repeatCount: 1),
            TrainingStep(name: "18mm指力悬挂", isRest: false, singleDuration: 10, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 3, repeatCount: 1),
            TrainingStep(name: "10mm指力悬挂", isRest: false, singleDuration: 10, repeatCount: 1)
        ]

        let groups = (1...5).map { index in
            TrainingGroup(groupNumber: index, steps: steps)
        }

        return TrainingPlan(
            stableId: "plan_finger",
            name: "指力悬吊训练",
            summary: "每循环包含 5 组训练，不同指孔宽度悬挂训练",
            groups: groups,
            defaultLoopCount: 3,
            defaultGroupRestSeconds: 20,
            defaultLoopRestSeconds: 60
        )
    }()

    private static func fingerWarmupGroup(groupNumber: Int, duration: Int) -> TrainingGroup {
        TrainingGroup(groupNumber: groupNumber, steps: [
            TrainingStep(name: "40mm指力悬挂", isRest: false, singleDuration: duration, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 5, repeatCount: 1),
            TrainingStep(name: "30mm指力悬挂", isRest: false, singleDuration: duration, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 5, repeatCount: 1),
            TrainingStep(name: "25mm指力悬挂", isRest: false, singleDuration: duration, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 5, repeatCount: 1),
            TrainingStep(name: "18mm指力悬挂", isRest: false, singleDuration: duration, repeatCount: 1),
            TrainingStep(name: "休息", isRest: true, singleDuration: 5, repeatCount: 1),
            TrainingStep(name: "指洞悬挂", isRest: false, singleDuration: duration, repeatCount: 1)
        ])
    }

    static let plan3: TrainingPlan = {
        let groups = [
            fingerWarmupGroup(groupNumber: 1, duration: 5),
            fingerWarmupGroup(groupNumber: 2, duration: 8),
            fingerWarmupGroup(groupNumber: 3, duration: 10),
            fingerWarmupGroup(groupNumber: 4, duration: 10)
        ]

        return TrainingPlan(
            stableId: "plan_finger_warmup",
            name: "手指热身训练",
            summary: "每循环包含 4 组训练，依次进行 40mm、30mm、25mm、18mm 与指洞悬挂",
            groups: groups,
            defaultLoopCount: 1,
            defaultGroupRestSeconds: 10,
            defaultLoopRestSeconds: 60,
            defaultGroupRestArray: [10, 15, 20]
        )
    }()

    static let all: [TrainingPlan] = [plan1, plan2, plan3]
}
