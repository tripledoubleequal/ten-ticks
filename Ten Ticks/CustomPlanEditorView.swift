import SwiftUI

struct CustomPlanEditorView: View {
    let initialPlan: CustomPlan?
    let onSave: (CustomPlan) -> Void

    @Environment(\.presentationMode) var presentationMode
    @EnvironmentObject var profileStore: UserProfileStore

    @State private var draft: CustomPlan
    @State private var loopRestTexts: [String]
    @State private var showEmptyNameAlert = false

    private var isEditing: Bool {
        initialPlan != nil
    }

    private let numberFormatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .none
        return f
    }()

    init(initialPlan: CustomPlan?, onSave: @escaping (CustomPlan) -> Void) {
        self.initialPlan = initialPlan
        self.onSave = onSave
        let plan = initialPlan ?? CustomPlan.makeNewDraft()
        _draft = State(initialValue: plan)

        var texts: [String] = []
        for i in 0..<8 {
            if i < plan.loopRestBetweenLoops.count {
                texts.append(String(min(300, max(1, plan.loopRestBetweenLoops[i]))))
            } else {
                texts.append("60")
            }
        }
        _loopRestTexts = State(initialValue: texts)
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            fixedHeader
            Divider()
            ScrollView {
                contentStack
            }
            .background(profileStore.currentTheme.background)
        }
        .background(profileStore.currentTheme.background)
        .alert("方案名称不能为空", isPresented: $showEmptyNameAlert) {
            Button("好的", role: .cancel) {}
        } message: {
            Text("请输入一个可识别的方案名称后再保存。")
        }
    }

    @ViewBuilder
    private var topBar: some View {
        HStack {
            Button("取消") {
                presentationMode.wrappedValue.dismiss()
            }
            .foregroundColor(profileStore.currentTheme.primary)

            Spacer()

            Text(isEditing ? "编辑自定义训练" : "新建自定义训练")
                .font(.headline)
                .foregroundColor(profileStore.currentTheme.textPrimary)

            Spacer()

            Button("保存") {
                save()
            }
            .bold()
            .foregroundColor(profileStore.currentTheme.primary)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
        .background(profileStore.currentTheme.background)
    }

    @ViewBuilder
    private var fixedHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("方案名称与循环")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            StableNameField(placeholder: "请输入方案名称", text: $draft.name)

            Stepper(value: $draft.loopCount, in: 1...9) {
                Text("循环次数：\(draft.loopCount) 次")
                    .foregroundColor(profileStore.currentTheme.textPrimary)
            }
            .onChange(of: draft.loopCount) { _ in
                syncDraftLoopRests()
            }

            Text("单次循环：\(formatTime(draft.singleLoopDuration)) · 总时长：\(formatTime(draft.totalDuration))")
                .font(.caption2)
                .foregroundColor(profileStore.currentTheme.textSecondary)
        }
        .padding()
        .background(profileStore.currentTheme.card)
        .cornerRadius(12)
        .padding(.horizontal)
        .padding(.bottom, 8)
        .background(profileStore.currentTheme.background)
    }

    @ViewBuilder
    private var contentStack: some View {
        VStack(spacing: 16) {
            ForEach(Array(draft.groups.enumerated()), id: \.element.id) { index, group in
                groupCard(groupIndex: index, group: $draft.groups[index])
            }

            Button(action: addGroup) {
                Label("添加新的一组", systemImage: "plus.circle")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
            .tint(profileStore.currentTheme.primary)

            if draft.loopCount > 1 {
                loopRestSection
            }

            Button(action: save) {
                Text("保存方案")
                    .bold()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.borderedProminent)
            .tint(profileStore.currentTheme.primary)
            .padding(.top, 8)
        }
        .padding()
    }

    @ViewBuilder
    private var loopRestSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("循环间休息（每两次循环之间独立设置）")
                .font(.subheadline)
                .bold()
                .foregroundColor(profileStore.currentTheme.textPrimary)

            ForEach(0..<(draft.loopCount - 1), id: \.self) { index in
                loopRestRow(index: index)
                if index < draft.loopCount - 2 {
                    Divider()
                }
            }
        }
        .padding()
        .background(profileStore.currentTheme.card)
        .cornerRadius(12)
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
            .frame(width: 64)
            .textFieldStyle(.roundedBorder)
            Text("秒")
                .foregroundColor(profileStore.currentTheme.textPrimary)
        }
    }

    @ViewBuilder
    private func groupCard(groupIndex: Int, group: Binding<CustomGroup>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("第 \(groupIndex + 1) 组")
                    .font(.subheadline)
                    .bold()
                    .foregroundColor(profileStore.currentTheme.textPrimary)
                Spacer()
                if draft.groups.count > 1 {
                    Button(role: .destructive) {
                        removeGroup(at: groupIndex)
                    } label: {
                        Text("删除本组")
                            .font(.caption)
                    }
                }
            }

            ForEach(group.steps) { $step in
                stepRow(step: $step, groupIndex: groupIndex, stepID: step.id)
                Divider()
            }

            HStack(spacing: 12) {
                Button {
                    addStep(to: groupIndex, isRest: false)
                } label: {
                    Label("添加动作", systemImage: "plus")
                }

                Button {
                    addStep(to: groupIndex, isRest: true)
                } label: {
                    Label("添加休息", systemImage: "plus")
                }
            }
            .font(.caption)
            .tint(profileStore.currentTheme.primary)

            if groupIndex < draft.groups.count - 1 {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("↳ 第 \(groupIndex + 1) → \(groupIndex + 2) 组休息")
                            .foregroundColor(profileStore.currentTheme.accent)
                        Text("范围 1~300 秒")
                            .font(.caption2)
                            .foregroundColor(profileStore.currentTheme.textSecondary)
                    }
                    Spacer()
                    TextField("秒", value: groupRestBinding(index: groupIndex), formatter: numberFormatter)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        .textFieldStyle(.roundedBorder)
                    Text("秒")
                        .foregroundColor(profileStore.currentTheme.textPrimary)
                }
            }
        }
        .padding()
        .background(profileStore.currentTheme.card)
        .cornerRadius(12)
    }

    @ViewBuilder
    private func stepRow(step: Binding<CustomStep>, groupIndex: Int, stepID: UUID) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(step.wrappedValue.isRest ? "休息" : "动作")
                    .font(.caption)
                    .foregroundColor(step.wrappedValue.isRest ? profileStore.currentTheme.rest : profileStore.currentTheme.textPrimary)
                Spacer()
                Text("共 \(step.wrappedValue.totalDuration)s")
                    .font(.caption2)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
                Button(role: .destructive) {
                    removeStep(groupIndex: groupIndex, stepID: stepID)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
            }

            if !step.wrappedValue.isRest {
                StableStepNameField(
                    placeholder: "动作名称",
                    text: step.name
                )
            }

            HStack(spacing: 8) {
                Text("时长")
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
                TextField("秒", value: step.duration, formatter: numberFormatter)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64)
                    .textFieldStyle(.roundedBorder)
                Text("秒")
                    .font(.caption)
                    .foregroundColor(profileStore.currentTheme.textPrimary)

                Spacer()

                if !step.wrappedValue.isRest {
                    Text("次数")
                        .font(.caption)
                        .foregroundColor(profileStore.currentTheme.textSecondary)
                    Stepper(value: step.repeatCount, in: 1...99) {
                        Text("\(step.wrappedValue.repeatCount) 次")
                            .font(.caption)
                    }
                    .labelsHidden()
                    Text("\(step.wrappedValue.repeatCount) 次")
                        .font(.caption)
                        .foregroundColor(profileStore.currentTheme.textPrimary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func groupRestBinding(index: Int) -> Binding<Int> {
        Binding(
            get: {
                if index < draft.groupRestBetweenGroups.count {
                    return draft.groupRestBetweenGroups[index]
                }
                return 60
            },
            set: { newValue in
                let clamped = min(300, max(1, newValue))
                if index < draft.groupRestBetweenGroups.count {
                    draft.groupRestBetweenGroups[index] = clamped
                } else {
                    draft.syncRestArrays()
                    if index < draft.groupRestBetweenGroups.count {
                        draft.groupRestBetweenGroups[index] = clamped
                    }
                }
            }
        )
    }

    private func syncDraftLoopRests() {
        let needed = max(0, draft.loopCount - 1)
        var values: [Int] = []
        for i in 0..<needed {
            let val = min(300, max(1, Int(loopRestTexts[i]) ?? 60))
            values.append(val)
        }
        draft.loopRestBetweenLoops = values
        draft.syncRestArrays()
    }

    private func addGroup() {
        draft.groups.append(
            CustomGroup(steps: [
                CustomStep(name: "动作", isRest: false, duration: 30, repeatCount: 1),
                CustomStep(name: "休息", isRest: true, duration: 10, repeatCount: 1)
            ])
        )
        draft.syncRestArrays()
    }

    private func removeGroup(at index: Int) {
        guard draft.groups.count > 1, index < draft.groups.count else { return }
        draft.groups.remove(at: index)
        draft.syncRestArrays()
    }

    private func addStep(to groupIndex: Int, isRest: Bool) {
        guard groupIndex < draft.groups.count else { return }
        let step = CustomStep(
            name: isRest ? "休息" : "动作",
            isRest: isRest,
            duration: isRest ? 10 : 30,
            repeatCount: 1
        )
        draft.groups[groupIndex].steps.append(step)
    }

    private func removeStep(groupIndex: Int, stepID: UUID) {
        guard groupIndex < draft.groups.count else { return }
        if let idx = draft.groups[groupIndex].steps.firstIndex(where: { $0.id == stepID }) {
            draft.groups[groupIndex].steps.remove(at: idx)
        }
    }

    private func save() {
        var finalPlan = draft
        finalPlan.name = finalPlan.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if finalPlan.name.isEmpty {
            showEmptyNameAlert = true
            return
        }

        finalPlan.loopCount = min(9, max(1, finalPlan.loopCount))
        for gIdx in finalPlan.groups.indices {
            for sIdx in finalPlan.groups[gIdx].steps.indices {
                finalPlan.groups[gIdx].steps[sIdx].duration =
                    min(300, max(1, finalPlan.groups[gIdx].steps[sIdx].duration))
                finalPlan.groups[gIdx].steps[sIdx].repeatCount =
                    min(99, max(1, finalPlan.groups[gIdx].steps[sIdx].repeatCount))

                if finalPlan.groups[gIdx].steps[sIdx].isRest {
                    finalPlan.groups[gIdx].steps[sIdx].name = "休息"
                } else {
                    finalPlan.groups[gIdx].steps[sIdx].name =
                        finalPlan.groups[gIdx].steps[sIdx].name.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }

        if finalPlan.loopCount > 1 {
            var loopRests: [Int] = []
            for i in 0..<(finalPlan.loopCount - 1) {
                let val = min(300, max(1, Int(loopRestTexts[i]) ?? 60))
                loopRests.append(val)
            }
            finalPlan.loopRestBetweenLoops = loopRests
        } else {
            finalPlan.loopRestBetweenLoops = []
        }

        finalPlan.syncRestArrays()
        onSave(finalPlan)
        presentationMode.wrappedValue.dismiss()
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d分%02d秒", m, s)
    }
}

// MARK: - 稳定中文输入子视图

struct StableNameField: View {
    let placeholder: String
    @Binding var text: String
    private let stableBinding: Binding<String>

    init(placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
        self.stableBinding = Binding<String>(
            get: { text.wrappedValue },
            set: { newValue in
                if newValue != text.wrappedValue {
                    text.wrappedValue = newValue
                }
            }
        )
    }

    var body: some View {
        TextField(placeholder, text: stableBinding)
            .textFieldStyle(.roundedBorder)
    }
}

struct StableStepNameField: View {
    let placeholder: String
    @Binding var text: String
    private let stableBinding: Binding<String>

    init(placeholder: String, text: Binding<String>) {
        self.placeholder = placeholder
        self._text = text
        self.stableBinding = Binding<String>(
            get: { text.wrappedValue },
            set: { newValue in
                if newValue != text.wrappedValue {
                    text.wrappedValue = newValue
                }
            }
        )
    }

    var body: some View {
        TextField(placeholder, text: stableBinding)
            .textFieldStyle(.roundedBorder)
    }
}

// MARK: - 自定义训练列表页

struct CustomTrainingView: View {
    @EnvironmentObject var profileStore: UserProfileStore

    @State private var plans: [CustomPlan] = []
    @State private var showEditor = false
    @State private var editingPlan: CustomPlan?

    @State private var pendingStartPlan: CustomPlan?
    @State private var showThemedStartModal = false

    @State private var activePlan: TrainingPlan?
    @State private var activeAdjustment: PlanAdjustment?
    @State private var showTimer = false

    @State private var renamingPlan: CustomPlan?
    @State private var renameText: String = ""
    @State private var showRenameAlert = false
    @State private var sharingPlan: CustomPlan?

    private let trainingStartTip = "请根据自身实际情况调整训练强度，推荐初学者采用不完全悬空、手指承担部分体重的训练方式，循序渐进，日积跬步！"

    var body: some View {
        NavigationView {
            List {
                if plans.isEmpty {
                    Text("还没有自定义训练方案，点击右上角 + 新建")
                        .foregroundColor(profileStore.currentTheme.textSecondary)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16)
                                .fill(profileStore.currentTheme.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(profileStore.currentTheme.textSecondary.opacity(0.12), lineWidth: 1)
                        )
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                } else {
                    ForEach(plans) { plan in
                        planRow(plan: plan)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppBackgroundView(preferredName: "bg_custom"))
            .navigationTitle("自定义训练")
            .navigationBarItems(trailing: Button(action: {
                showEditor = true
            }) {
                Image(systemName: "plus")
                    .font(.title3)
                    .foregroundColor(profileStore.currentTheme.primary)
            })
            .onAppear {
                plans = CustomPlanStorage.loadAll()
            }
            .sheet(isPresented: $showEditor) {
                CustomPlanEditorView(initialPlan: nil) { newPlan in
                    plans.append(newPlan)
                    CustomPlanStorage.saveAll(plans)
                }
                .environmentObject(profileStore)
            }
            .sheet(item: $editingPlan) { plan in
                CustomPlanEditorView(initialPlan: plan) { updatedPlan in
                    if let idx = plans.firstIndex(where: { $0.id == updatedPlan.id }) {
                        plans[idx] = updatedPlan
                        CustomPlanStorage.saveAll(plans)
                    }
                }
                .environmentObject(profileStore)
            }
            .sheet(item: $sharingPlan) { plan in
                SharePlaceholderView(
                    text: "我在 Ten Ticks 创建了自定义训练「\(plan.displayName)」，循环 \(plan.loopCount) 次，总时长 \(formatTime(plan.totalDuration))，一起来练！"
                )
            }
            .alert("重命名方案", isPresented: $showRenameAlert) {
                TextField("方案名称", text: $renameText)
                Button("取消", role: .cancel) {
                    renamingPlan = nil
                }
                Button("保存") {
                    if let plan = renamingPlan {
                        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !trimmed.isEmpty, let idx = plans.firstIndex(where: { $0.id == plan.id }) {
                            plans[idx].name = trimmed
                            CustomPlanStorage.saveAll(plans)
                        }
                    }
                    renamingPlan = nil
                }
            } message: {
                Text("输入新的训练方案名称（仅修改自己的方案）")
            }
            .overlay {
                if showThemedStartModal, let plan = pendingStartPlan {
                    ThemedModal(
                        title: "准备开始训练",
                        message: "\(plan.displayName)\n循环 \(plan.loopCount) 次\n本次训练总时长：\(formatTime(plan.totalDuration))\n要开始吗？",
                        tip: trainingStartTip,
                        primaryTitle: "开始",
                        primaryAction: {
                            showThemedStartModal = false
                            activePlan = plan.toTrainingPlan()
                            activeAdjustment = plan.toPlanAdjustment()
                            showTimer = true
                        },
                        secondaryTitle: "取消",
                        secondaryAction: { showThemedStartModal = false }
                    )
                }
            }
            .fullScreenCover(isPresented: $showTimer) {
                if let plan = activePlan, let adj = activeAdjustment {
                    TrainingTimerView(plan: plan, adjustment: adj)
                        .environmentObject(profileStore)
                }
            }
        }
    }

    @ViewBuilder
    private func planRow(plan: CustomPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(plan.displayName)
                .font(.headline)
                .foregroundColor(profileStore.currentTheme.textPrimary)

            Text("循环 \(plan.loopCount) 次 · 单次循环 \(formatTime(plan.singleLoopDuration))")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            Text("总时长：\(formatTime(plan.totalDuration))")
                .font(.subheadline)
                .bold()
                .foregroundColor(profileStore.currentTheme.textPrimary)

            HStack(spacing: 12) {
                Button("开始训练") {
                    pendingStartPlan = plan
                    showThemedStartModal = true
                }
                .buttonStyle(.borderedProminent)
                .tint(profileStore.currentTheme.primary)

                Menu {
                    Button("编辑") {
                        editingPlan = plan
                    }
                    Button("重命名方案") {
                        renamingPlan = plan
                        renameText = plan.displayName
                        showRenameAlert = true
                    }
                    Button("分享（占位）") {
                        sharingPlan = plan
                    }
                    Button("删除", role: .destructive) {
                        deletePlan(plan)
                    }
                } label: {
                    Label("更多", systemImage: "ellipsis.circle")
                }
                .tint(profileStore.currentTheme.primary)
            }
            .font(.caption)
            .padding(.top, 4)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(profileStore.currentTheme.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(profileStore.currentTheme.textSecondary.opacity(0.12), lineWidth: 1)
        )
        .contextMenu {
            Button("重命名方案") {
                renamingPlan = plan
                renameText = plan.displayName
                showRenameAlert = true
            }
            Button("分享（占位）") {
                sharingPlan = plan
            }
            Button("删除", role: .destructive) {
                deletePlan(plan)
            }
        }
    }

    private func deletePlan(_ plan: CustomPlan) {
        plans.removeAll { $0.id == plan.id }
        CustomPlanStorage.saveAll(plans)
    }

    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d分%02d秒", m, s)
    }
}
