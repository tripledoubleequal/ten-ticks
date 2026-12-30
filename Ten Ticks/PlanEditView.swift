import SwiftUI

struct PlanEditView: View {
    let plan: TrainingPlan
    let initialAdjustment: PlanAdjustment
    let onSave: (PlanAdjustment) -> Void

    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var profileStore: UserProfileStore

    @State private var loopCount: Int
    @State private var groupRestTexts: [String]
    @State private var loopRestTexts: [String]

    init(plan: TrainingPlan, initialAdjustment: PlanAdjustment, onSave: @escaping (PlanAdjustment) -> Void) {
        self.plan = plan
        self.initialAdjustment = initialAdjustment
        self.onSave = onSave
        _loopCount = State(initialValue: initialAdjustment.loopCount)

        var gTexts: [String] = []
        let gCount = max(0, plan.groups.count - 1)
        for i in 0..<gCount {
            if i < initialAdjustment.groupRestBetweenGroups.count {
                gTexts.append(String(initialAdjustment.groupRestBetweenGroups[i]))
            } else {
                gTexts.append(String(plan.defaultGroupRestSeconds))
            }
        }
        _groupRestTexts = State(initialValue: gTexts)

        var lTexts: [String] = []
        for i in 0..<8 {
            if i < initialAdjustment.loopRestBetweenLoops.count {
                lTexts.append(String(initialAdjustment.loopRestBetweenLoops[i]))
            } else {
                lTexts.append(String(plan.defaultLoopRestSeconds))
            }
        }
        _loopRestTexts = State(initialValue: lTexts)
    }

    var body: some View {
        NavigationView {
            Form {
                summarySection
                groupSections
                loopRestSection
                saveSection
            }
            .scrollContentBackground(.hidden)
            .background(profileStore.currentTheme.background)
            .navigationTitle("调整方案")
            .navigationBarItems(
                leading: Button("取消") {
                    presentationMode.wrappedValue.dismiss()
                }
                .foregroundColor(profileStore.currentTheme.primary)
            )
        }
    }

    // MARK: - 顶部摘要 + 循环次数

    @ViewBuilder
    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(plan.name)
                    .font(.headline)
                    .foregroundColor(profileStore.currentTheme.textPrimary)
                Text(plan.summary)
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textSecondary)

                let draft = draftAdjustment()
                Text("单次循环时长：\(formatTime(plan.singleLoopDuration(groupRests: draft.groupRestBetweenGroups)))")
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
                Text("本次训练总时长：\(formatTime(plan.totalDuration(adjustment: draft)))")
                    .font(.subheadline)
                    .bold()
                    .foregroundColor(profileStore.currentTheme.textPrimary)
            }
            .listRowBackground(profileStore.currentTheme.card)

            Stepper(value: $loopCount, in: 1...9) {
                Text("循环次数：\(loopCount) 次")
                    .foregroundColor(profileStore.currentTheme.textPrimary)
            }
            .listRowBackground(profileStore.currentTheme.card)
        }
    }

    // MARK: - 各组内容

    @ViewBuilder
    private var groupSections: some View {
        ForEach(Array(plan.groups.enumerated()), id: \.element.id) { groupIndex, group in
            Section(header: Text("第 \(group.groupNumber) 组内容")
                .foregroundColor(profileStore.currentTheme.textSecondary)) {
                ForEach(group.steps) { step in
                    stepRow(step: step)
                        .listRowBackground(profileStore.currentTheme.card)
                }

                if groupIndex < plan.groups.count - 1 {
                    groupRestRow(groupIndex: groupIndex)
                        .listRowBackground(profileStore.currentTheme.card)
                }
            }
        }
    }

    @ViewBuilder
    private func stepRow(step: TrainingStep) -> some View {
        HStack {
            Text(step.isRest ? "休息" : step.name)
                .foregroundColor(step.isRest ? profileStore.currentTheme.rest : profileStore.currentTheme.textPrimary)
            Spacer()
            if step.repeatCount > 1 {
                Text("\(step.singleDuration)s × \(step.repeatCount)次 = \(step.totalDuration)s")
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
            } else {
                Text("\(step.totalDuration)s")
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func groupRestRow(groupIndex: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("↳ 第 \(groupIndex + 1) → \(groupIndex + 2) 组休息")
                    .foregroundColor(profileStore.currentTheme.accent)
                Text("范围 1~300 秒")
                    .font(.caption2)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
            }
            Spacer()
            TextField("秒", text: Binding(
                get: { groupRestTexts[groupIndex] },
                set: { groupRestTexts[groupIndex] = $0 }
            ))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            Text("秒")
                .foregroundColor(profileStore.currentTheme.textPrimary)
        }
    }

    // MARK: - 循环间休息

    @ViewBuilder
    private var loopRestSection: some View {
        if loopCount > 1 {
            Section(header: Text("循环间休息（每两次循环之间独立设置）")
                .foregroundColor(profileStore.currentTheme.textSecondary)) {
                ForEach(0..<(loopCount - 1), id: \.self) { index in
                    loopRestRow(index: index)
                        .listRowBackground(profileStore.currentTheme.card)
                }
            }
        }
    }

    @ViewBuilder
    private func loopRestRow(index: Int) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("第 \(index + 1) → \(index + 2) 循环")
                    .foregroundColor(profileStore.currentTheme.textPrimary)
                Text("范围 1~300 秒")
                    .font(.caption2)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
            }
            Spacer()
            TextField("秒", text: Binding(
                get: { loopRestTexts[index] },
                set: { loopRestTexts[index] = $0 }
            ))
            .keyboardType(.numberPad)
            .multilineTextAlignment(.trailing)
            .frame(width: 70)
            Text("秒")
                .foregroundColor(profileStore.currentTheme.textPrimary)
        }
    }

    // MARK: - 保存按钮

    @ViewBuilder
    private var saveSection: some View {
        Section {
            Button("保存调整") {
                save()
            }
            .frame(maxWidth: .infinity, alignment: .center)
            .foregroundColor(profileStore.currentTheme.primary)
            .listRowBackground(profileStore.currentTheme.card)
        }
    }

    // MARK: - 数据逻辑

    private func draftAdjustment() -> PlanAdjustment {
        let gCount = max(0, plan.groups.count - 1)
        var groupRests: [Int] = []
        for i in 0..<gCount {
            let val = clamp(Int(groupRestTexts[i]) ?? plan.defaultGroupRestSeconds)
            groupRests.append(val)
        }

        var loopRests: [Int] = []
        if loopCount > 1 {
            for i in 0..<(loopCount - 1) {
                let val = clamp(Int(loopRestTexts[i]) ?? plan.defaultLoopRestSeconds)
                loopRests.append(val)
            }
        }

        return PlanAdjustment(
            loopCount: loopCount,
            groupRestBetweenGroups: groupRests,
            loopRestBetweenLoops: loopRests
        )
    }

    private func save() {
        onSave(draftAdjustment())
        presentationMode.wrappedValue.dismiss()
    }

    private func clamp(_ value: Int) -> Int {
        min(300, max(1, value))
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d分%02d秒", m, s)
    }
}
