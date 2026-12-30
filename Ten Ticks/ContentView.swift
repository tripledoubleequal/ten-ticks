import SwiftUI

struct ContentView: View {
    @StateObject private var profileStore = UserProfileStore()

    var body: some View {
        TabView {
            RecommendView()
                .tabItem { Label("训练推荐", systemImage: "star.fill") }

            CustomTrainingView()
                .tabItem { Label("自定义训练", systemImage: "slider.horizontal.3") }

            ProfileView()
                .tabItem { Label("我的", systemImage: "person.fill") }
        }
        .environmentObject(profileStore)
        .accentColor(profileStore.currentTheme.primary)
        .preferredColorScheme(profileStore.currentTheme.isDark ? .dark : .light)
        .onAppear {
            applyTabBarAppearance()
        }
        .onChange(of: profileStore.themeIndex) { _ in
            applyTabBarAppearance()
        }
    }

    private func applyTabBarAppearance() {
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(profileStore.currentTheme.background)
        appearance.shadowColor = UIColor(profileStore.currentTheme.textSecondary.opacity(0.25))

        let itemAppearance = UITabBarItemAppearance()
        itemAppearance.normal.iconColor = UIColor(profileStore.currentTheme.textSecondary)
        itemAppearance.normal.titleTextAttributes = [
            .foregroundColor: UIColor(profileStore.currentTheme.textSecondary)
        ]
        itemAppearance.selected.iconColor = UIColor(profileStore.currentTheme.primary)
        itemAppearance.selected.titleTextAttributes = [
            .foregroundColor: UIColor(profileStore.currentTheme.primary)
        ]
        appearance.stackedLayoutAppearance = itemAppearance
        appearance.inlineLayoutAppearance = itemAppearance
        appearance.compactInlineLayoutAppearance = itemAppearance

        UITabBar.appearance().standardAppearance = appearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}

// MARK: - 主题化自定义弹窗

struct ThemedModal: View {
    @EnvironmentObject var profileStore: UserProfileStore

    let title: String
    let message: String
    let tip: String?
    let primaryTitle: String
    let primaryRole: ButtonRole?
    let primaryAction: () -> Void
    let secondaryTitle: String
    let secondaryAction: () -> Void

    init(
        title: String,
        message: String,
        tip: String? = nil,
        primaryTitle: String,
        primaryRole: ButtonRole? = nil,
        primaryAction: @escaping () -> Void,
        secondaryTitle: String = "取消",
        secondaryAction: @escaping () -> Void = {}
    ) {
        self.title = title
        self.message = message
        self.tip = tip
        self.primaryTitle = primaryTitle
        self.primaryRole = primaryRole
        self.primaryAction = primaryAction
        self.secondaryTitle = secondaryTitle
        self.secondaryAction = secondaryAction
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture { secondaryAction() }

            VStack(spacing: 14) {
                Text(title)
                    .font(.headline)
                    .foregroundColor(profileStore.currentTheme.textPrimary)

                Text(message)
                    .font(.subheadline)
                    .foregroundColor(profileStore.currentTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)

                if let tip = tip, !tip.isEmpty {
                    Text(tip)
                        .font(.caption)
                        .foregroundColor(profileStore.currentTheme.textSecondary.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 2)
                }

                Divider()
                    .background(profileStore.currentTheme.textSecondary.opacity(0.25))

                HStack(spacing: 0) {
                    Button(secondaryTitle) {
                        secondaryAction()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(profileStore.currentTheme.textSecondary)

                    Divider()
                        .frame(height: 20)
                        .background(profileStore.currentTheme.textSecondary.opacity(0.25))

                    Button(primaryTitle) {
                        primaryAction()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .foregroundColor(
                        primaryRole == .destructive ? Color.red : profileStore.currentTheme.primary
                    )
                }
                .font(.subheadline)
            }
            .padding()
            .frame(maxWidth: 310)
            .background(profileStore.currentTheme.card)
            .cornerRadius(16)
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(profileStore.currentTheme.textSecondary.opacity(0.15), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.35), radius: 16, x: 0, y: 8)
        }
    }
}

// MARK: - 训练推荐页

struct RecommendView: View {
    @EnvironmentObject var profileStore: UserProfileStore

    @State private var adjustments: [String: PlanAdjustment] = [:]
    @State private var editingPlan: TrainingPlan?
    @State private var pendingPlan: TrainingPlan?
    @State private var pendingAdjustment: PlanAdjustment?
    @State private var showThemedStartModal = false
    @State private var activePlan: TrainingPlan?
    @State private var activeAdjustment: PlanAdjustment?
    @State private var showTimer = false
    @State private var showResetAlertForPlan: TrainingPlan?
    @State private var showThemedResetModal = false

    private let trainingStartTip = "请根据自身实际情况调整训练强度，推荐初学者采用不完全悬空、手指承担部分体重的训练方式，循序渐进，日积跬步！"

    var body: some View {
        NavigationView {
            List {
                ForEach(BuiltInPlans.all) { plan in
                    planRow(plan: plan)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppBackgroundView(preferredName: "bg_recommend"))
            .navigationTitle("训练推荐")
            .onAppear { loadAllAdjustments() }
            .sheet(item: $editingPlan) { plan in
                PlanEditView(
                    plan: plan,
                    initialAdjustment: adjustments[plan.stableId] ?? plan.defaultAdjustment
                ) { newAdjustment in
                    adjustments[plan.stableId] = newAdjustment
                    PlanStorage.save(newAdjustment, for: plan.stableId)
                }
                .environmentObject(profileStore)
            }
            .overlay {
                if showThemedStartModal, let plan = pendingPlan, let adj = pendingAdjustment {
                    ThemedModal(
                        title: "准备开始训练",
                        message: "\(plan.name)\n循环 \(adj.loopCount) 次\n本次训练总时长：\(formatTime(plan.totalDuration(adjustment: adj)))\n要开始吗？",
                        tip: trainingStartTip,
                        primaryTitle: "开始",
                        primaryAction: {
                            showThemedStartModal = false
                            activePlan = plan
                            activeAdjustment = adj
                            showTimer = true
                        },
                        secondaryTitle: "取消",
                        secondaryAction: { showThemedStartModal = false }
                    )
                }
                if showThemedResetModal, let plan = showResetAlertForPlan {
                    ThemedModal(
                        title: "复原训练方案",
                        message: "复原后将抹除该方案的所有调整记录，恢复为默认训练方案，确定复原吗？",
                        primaryTitle: "确定复原",
                        primaryRole: .destructive,
                        primaryAction: {
                            showThemedResetModal = false
                            PlanStorage.remove(for: plan.stableId)
                            adjustments[plan.stableId] = plan.defaultAdjustment
                            showResetAlertForPlan = nil
                        },
                        secondaryTitle: "取消",
                        secondaryAction: {
                            showThemedResetModal = false
                            showResetAlertForPlan = nil
                        }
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
    private func planRow(plan: TrainingPlan) -> some View {
        let adjustment = adjustments[plan.stableId] ?? plan.defaultAdjustment
        let hasAdjusted = PlanStorage.hasAdjustment(for: plan.stableId)
        let dangerColor = profileStore.currentTheme.isDark
            ? Color(hex: 0xC96F5F)
            : Color(hex: 0xD94336)

        VStack(alignment: .leading, spacing: 10) {
            Text(plan.name)
                .font(.headline)
                .foregroundColor(profileStore.currentTheme.textPrimary)

            Text(plan.summary)
                .font(.subheadline)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            Text("单次循环：\(formatTime(plan.singleLoopDuration(groupRests: adjustment.groupRestBetweenGroups)))")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            Text("循环次数：\(adjustment.loopCount) 次")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            Text("本次总时长：\(formatTime(plan.totalDuration(adjustment: adjustment)))")
                .font(.subheadline)
                .bold()
                .foregroundColor(profileStore.currentTheme.textPrimary)

            HStack(spacing: 10) {
                Button("开始训练") {
                    pendingPlan = plan
                    pendingAdjustment = adjustment
                    showThemedStartModal = true
                }
                .buttonStyle(.borderedProminent)
                .tint(profileStore.currentTheme.primary)
                .lineLimit(1)

                Button("调整方案") {
                    editingPlan = plan
                }
                .buttonStyle(.bordered)
                .tint(profileStore.currentTheme.primary)
                .lineLimit(1)

                if hasAdjusted {
                    Button {
                        showResetAlertForPlan = plan
                        showThemedResetModal = true
                    } label: {
                        Text("复原")
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .buttonStyle(.bordered)
                    .tint(dangerColor)
                }
            }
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
    }

    private func loadAllAdjustments() {
        var loaded: [String: PlanAdjustment] = [:]
        for plan in BuiltInPlans.all {
            loaded[plan.stableId] = PlanStorage.load(for: plan.stableId) ?? plan.defaultAdjustment
        }
        adjustments = loaded
    }

    func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%d分%02d秒", m, s)
    }
}

// MARK: - 我的页面

struct ProfileView: View {
    @EnvironmentObject var profileStore: UserProfileStore
    @State private var showNicknameEditor = false
    @State private var draftNickname = ""
    @State private var showThemeSheet = false

    var body: some View {
        NavigationView {
            List {
                profileHeaderSection
                statsSection
                uploadedSection
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(AppBackgroundView(preferredName: "bg_profile"))
            .navigationTitle("我的")
            .alert("修改昵称", isPresented: $showNicknameEditor) {
                TextField("输入昵称", text: $draftNickname)
                Button("取消", role: .cancel) {}
                Button("保存") {
                    profileStore.updateNickname(draftNickname)
                }
            } message: {
                Text("昵称允许重名，仅用于本机展示。")
            }
            .sheet(isPresented: $showThemeSheet) {
                themeSheetView
            }
        }
    }

    @ViewBuilder
    private var profileHeaderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Circle()
                    .fill(profileStore.currentTheme.primary.opacity(0.18))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Text(String(profileStore.nickname.prefix(1)))
                            .font(.title2)
                            .bold()
                            .foregroundColor(profileStore.currentTheme.primary)
                    )

                VStack(alignment: .leading, spacing: 4) {
                    Text(profileStore.nickname)
                        .font(.headline)
                        .foregroundColor(profileStore.currentTheme.textPrimary)
                    Text("今天是\(profileStore.nickname)注册的第 \(profileStore.registeredDays) 天")
                        .font(.caption)
                        .foregroundColor(profileStore.currentTheme.textSecondary)
                }

                Spacer()

                Button("修改昵称") {
                    draftNickname = profileStore.nickname
                    showNicknameEditor = true
                }
                .buttonStyle(.plain)
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.primary)
            }

            Divider()
                .background(profileStore.currentTheme.textSecondary.opacity(0.2))

            Button("选择配色方案") {
                showThemeSheet = true
            }
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundColor(profileStore.currentTheme.primary)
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
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 6, trailing: 16))
    }

    @ViewBuilder
    private var statsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("累计训练数据")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            HStack {
                Text("累计训练次数")
                    .foregroundColor(profileStore.currentTheme.textPrimary)
                Spacer()
                Text("\(profileStore.totalTrainingCount) 次")
                    .bold()
                    .foregroundColor(profileStore.currentTheme.textPrimary)
            }

            Divider()
                .background(profileStore.currentTheme.textSecondary.opacity(0.2))

            HStack {
                Text("累计训练时长")
                    .foregroundColor(profileStore.currentTheme.textPrimary)
                Spacer()
                Text("\(profileStore.totalTT) tt")
                    .bold()
                    .foregroundColor(profileStore.currentTheme.textPrimary)
            }

            Divider()
                .background(profileStore.currentTheme.textSecondary.opacity(0.2))

            Text("每 10 秒记为 1 tt")
                .font(.caption2)
                .foregroundColor(profileStore.currentTheme.textSecondary)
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
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    @ViewBuilder
    private var uploadedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("我上传的训练方案")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)

            Text("第一版暂未开放上传功能")
                .font(.caption)
                .foregroundColor(profileStore.currentTheme.textSecondary)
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
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 12, trailing: 16))
    }

    @ViewBuilder
    private var themeSheetView: some View {
        NavigationView {
            List {
                ForEach(themePalettes) { theme in
                    themeRow(theme: theme)
                        .listRowBackground(theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.white)
            .navigationTitle("选择配色")
            .navigationBarItems(
                trailing: Button("完成") {
                    showThemeSheet = false
                }
                .foregroundColor(profileStore.currentTheme.primary)
            )
        }
    }

    @ViewBuilder
    private func themeRow(theme: ThemePalette) -> some View {
        Button {
            profileStore.updateTheme(theme.id)
            showThemeSheet = false
        } label: {
            HStack {
                Circle()
                    .fill(theme.primary)
                    .frame(width: 20, height: 20)
                Text(theme.name)
                    .foregroundColor(theme.textPrimary)
                Spacer()
                if profileStore.themeIndex == theme.id {
                    Image(systemName: "checkmark")
                        .foregroundColor(theme.primary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Preview

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
    }
}
