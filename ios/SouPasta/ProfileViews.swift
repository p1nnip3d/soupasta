import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("soupasta-theme") private var theme = AppTheme.system

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    RecipeHeading(title: "Аккаунт")
                    VStack(alignment: .leading, spacing: 8) {
                        NavigationLink {
                            EmailAccountView()
                        } label: {
                            profileLink(model.account?.email ?? "Войти в SouPasta", icon: "NavAccount")
                        }
                        Text("Сохраняй историю и открывай свои рецепты с сайта и iPhone.")
                            .foregroundStyle(RecipeStyle.muted)
                    }
                    .padding(14)
                    .modifier(RecipeOutline())
                    VStack(alignment: .leading, spacing: 8) {
                        NavigationLink {
                            StoreSignInView()
                        } label: {
                            profileLink(model.storeConnected ? "\(model.shop.name) подключён" : "Войти в \(model.shop.name)", icon: "NavCart")
                        }
                        Text("Для подбора продуктов и покупок достаточно войти в Yerevan City по SMS или в Zovq по почте.")
                            .foregroundStyle(RecipeStyle.muted)
                    }
                    .padding(14)
                    .modifier(RecipeOutline(surface: RecipeStyle.panel))
                    #if DEBUG
                    DevServerToggle()
                    #endif
                    NavigationLink {
                        KitchenView()
                    } label: {
                        profileLink("Моя кухня", icon: "NavRecipes")
                            .padding(14)
                            .modifier(RecipeOutline())
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Оформление")
                            .font(RecipeStyle.font(16, relativeTo: .headline, weight: .semibold))
                            .accessibilityAddTraits(.isHeader)
                        HStack {
                            Label("Тема", systemImage: "circle.lefthalf.filled")
                            Spacer()
                            Picker("Тема", selection: $theme) {
                                ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                        }
                        .frame(minHeight: 44)
                    }
                    .padding(14)
                    .modifier(RecipeOutline())
                }
                .font(RecipeStyle.font(14, relativeTo: .subheadline))
                .foregroundStyle(RecipeStyle.ink)
                .modifier(RecipePageMargins())
            }
            .background(RecipeStyle.paper)
            .scrollEdgeEffectStyle(.soft, for: .top)
            .navigationTitle("Аккаунт и настройки")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } }
            }
        }
    }
    private func profileLink(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(icon).frame(width: 36, height: 36)
                .background(RecipeStyle.accentSoft, in: .rect(cornerRadius: 10))
            Text(title).font(RecipeStyle.font(16, relativeTo: .headline, weight: .semibold))
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold))
        }
        .foregroundStyle(RecipeStyle.ink)
        .frame(minHeight: 44)
        .contentShape(.rect)
    }
}

struct EmailAccountView: View {
    private enum Mode { case login, register, reset }
    @Environment(AppModel.self) private var model
    @State private var email = ""
    @State private var password = ""
    @State private var mode = Mode.login
    @State private var working = false
    @State private var message = ""

    var body: some View {
        Form {
            if let account = model.account {
                Section {
                    Label(account.email, systemImage: "envelope")
                    if !account.emailVerified {
                        Text("Подтверди почту по ссылке из письма, чтобы синхронизировать историю.")
                            .foregroundStyle(.secondary)
                        Button("Я подтвердил почту") {
                            run {
                                let verified = try await model.recheckVerification()
                                message = verified ? "Почта подтверждена." : "Подтверждение пока не получено. Открой ссылку из письма."
                            }
                        }
                        Button("Отправить письмо ещё раз") {
                            run {
                                try await model.sendVerification()
                                message = "Письмо отправлено."
                            }
                        }
                    } else {
                        Text(model.historyNote.isEmpty ? "История доступна на сайте и iPhone." : model.historyNote)
                            .foregroundStyle(.secondary)
                    }
                    Button("Выйти из SouPasta", role: .destructive) { model.signOut(); setMode(.login) }
                }
                .listRowBackground(RecipeStyle.surface)
                .disabled(working)
            } else {
                Section {
                    TextField("Электронная почта", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if mode != .reset {
                        SecureField("Пароль", text: $password)
                            .textContentType(mode == .register ? .newPassword : .password)
                    }
                    Button(actionLabel) { perform() }
                        .disabled(email.trimmed.isEmpty || (mode == .login && password.isEmpty) || (mode == .register && password.count < 8))
                } footer: {
                    Text(mode == .reset ? "Пришлём письмо со ссылкой для восстановления." : "Войди по почте, чтобы видеть свою историю на сайте и iPhone.")
                }
                .listRowBackground(RecipeStyle.surface)
                .disabled(working)
                Section {
                    if mode == .login {
                        Button("Создать аккаунт") { setMode(.register) }
                        Button("Забыл пароль") { setMode(.reset) }
                    } else {
                        Button("Вернуться ко входу") { setMode(.login) }
                    }
                }
                .listRowBackground(RecipeStyle.surface)
                .disabled(working)
            }
            if working { ProgressView() }
            if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
        }
        .font(RecipeStyle.font(16))
        .scrollContentBackground(.hidden)
        .background(RecipeStyle.paper)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("SouPasta")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var actionLabel: String {
        switch mode {
        case .login: "Войти"
        case .register: "Создать аккаунт"
        case .reset: "Отправить письмо"
        }
    }

    private func setMode(_ mode: Mode) {
        self.mode = mode
        password = ""
        message = ""
    }

    private func perform() {
        let address = email.trimmed
        let secret = password
        let action = mode
        password = ""
        run {
            if action == .reset {
                try await model.resetPassword(email: address)
                message = "Если аккаунт существует, на почту придёт ссылка."
            } else {
                try await model.signIn(email: address, password: secret, register: action == .register)
                if action == .register { message = "Проверь почту и подтверди адрес." }
            }
        }
    }

    private func run(_ operation: @escaping () async throws -> Void) {
        working = true
        message = ""
        Task {
            defer { working = false }
            do { try await operation() }
            catch { message = error.localizedDescription }
        }
    }
}

struct KitchenView: View {
    @Environment(AppModel.self) private var model
    @State private var equipment = ""
    @State private var allergies = ""
    @State private var message = ""
    @State private var diet = RecipeSettings.Diet.unrestricted
    @State private var calories: Int?

    var body: some View {
        Form {
            Section {
                TextField("Блендер, духовка, миксер", text: $equipment, axis: .vertical)
                    .accessibilityLabel("Приборы")
                    .lineLimit(2...5)
            } header: {
                Text("Какие приборы есть")
            } footer: {
                Text("Нож, плиту, кастрюлю и сковороду можно не вписывать.")
            }
            .listRowBackground(RecipeStyle.surface)
            Section {
                TextField("Молоко, арахис", text: $allergies, axis: .vertical)
                    .accessibilityLabel("Аллергии")
                    .lineLimit(2...5)
            } header: {
                Text("На что у тебя аллергия")
            } footer: {
                Text("Перечисли через запятую. Проверяй состав и следы аллергенов на упаковке.")
            }
            .listRowBackground(RecipeStyle.surface)
            Section("Предпочтения в питании") {
                Picker("Диета", selection: $diet) {
                    ForEach(RecipeSettings.Diet.allCases) { diet in
                        Text(diet.title).tag(diet)
                    }
                }
                TextField("Ккал в день", value: $calories, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Цель калорий на человека в день, необязательно")
            }
            .listRowBackground(RecipeStyle.surface)
            Section {
                Button("Сохранить", action: save)
                if !message.isEmpty { Text(message).foregroundStyle(.secondary) }
            } footer: {
                Text("Эти настройки будут учитываться при генерации рецептов на этом iPhone.")
            }
            .listRowBackground(RecipeStyle.surface)
        }
        .font(RecipeStyle.font(16))
        .scrollContentBackground(.hidden)
        .background(RecipeStyle.paper)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Моя кухня")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            equipment = model.settings.kitchen.equipment.joined(separator: ", ")
            allergies = model.settings.kitchen.allergies.joined(separator: ", ")
            diet = model.settings.kitchen.diet ?? .unrestricted
            calories = model.settings.kitchen.calories
        }
    }

    private func save() {
        if let calories, !(1000...6000).contains(calories) {
            message = "Укажи от 1 000 до 6 000 ккал или оставь поле пустым."
            return
        }
        let values = RecipeSettings.Kitchen(equipment: equipment.ingredientList, allergies: allergies.ingredientList,
                                            diet: diet == .unrestricted ? nil : diet, calories: calories)
        guard values.equipment.count <= 12, values.allergies.count <= 12,
              (values.equipment + values.allergies).allSatisfy({ $0.count <= 48 }) else {
            message = "До 12 названий на поле и до 48 символов на название."
            return
        }
        var settings = model.settings
        settings.kitchen = values
        model.saveSettings(settings)
        message = "Запомнил. Учту в следующих рецептах."
    }
}

#if DEBUG
/// Debug builds only: point the app at `npm start` on the Mac to try server changes before publishing.
private struct DevServerToggle: View {
    @Environment(AppModel.self) private var model
    @AppStorage(SouPastaAPI.devServerKey) private var enabled = false

    var body: some View {
        if let devServer = SouPastaAPI.devServer {
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Локальный сервер (Mac)", isOn: $enabled)
                    .tint(RecipeStyle.accent)
                    .onChange(of: enabled) { Task { await model.serverChanged() } }
                Text(enabled
                     ? "Приложение работает с " + devServer.absoluteString + ". Mac и iPhone должны быть в одной сети, на Mac запущен npm start."
                     : "Приложение работает с публичным сайтом.")
                    .font(RecipeStyle.font(12, relativeTo: .footnote))
                    .foregroundStyle(RecipeStyle.muted)
            }
            .padding(14)
            .modifier(RecipeOutline())
        }
    }
}
#endif
