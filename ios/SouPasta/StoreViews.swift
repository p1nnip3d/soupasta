import SwiftUI

struct CartView: View {
    @Environment(AppModel.self) private var model
    @State private var error = ""
    @State private var loading = false
    var signIn: () -> Void
    var browse: () -> Void
    var openRecipe: (Recipe, CartShoppingFocus?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                RecipeHeading(title: "Корзина")
                VStack(alignment: .leading, spacing: 12) {
                    ShopPicker()
                    if !model.storeConnected {
                        Text("Войди в \(model.shop.name) \(model.shop.usesPassword ? "по почте и паролю" : "по SMS"), чтобы увидеть свою корзину.")
                        Button("Войти в \(model.shop.name)", action: signIn)
                            .buttonStyle(StoreButtonStyle(prominent: true))
                        Button("Перейти к рецептам", action: browse)
                            .buttonStyle(StoreButtonStyle())
                    } else if model.addresses.isEmpty {
                        Text("Добавь адрес доставки в аккаунте магазина.")
                        Link("Открыть \(model.shop.name)", destination: model.shop.site)
                    } else {
                        AddressPicker().disabled(model.adjustingCart)
                        Button(loading ? "Обновляю корзину…" : "Обновить корзину", systemImage: "arrow.clockwise") {
                            Task { await refresh() }
                        }
                        .buttonStyle(StoreButtonStyle())
                        .disabled(loading || model.adjustingCart)
                        if let cart = model.cart { CartItemsView(cart: cart, openRecipe: openRecipe) }
                    }
                    if !error.isEmpty { Text(error).foregroundStyle(RecipeStyle.error) }
                }
                .font(RecipeStyle.font(14, relativeTo: .subheadline))
                .foregroundStyle(RecipeStyle.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 32)
            .modifier(RecipePageMargins())
        }
        .background(RecipeStyle.paper)
        .task(id: model.addressID) { await refresh() }
        .refreshable { await refresh() }
    }

    private func refresh() async {
        guard model.storeConnected, model.addressID != nil else { return }
        error = ""
        loading = true
        defer { loading = false }
        do { try await model.refreshCart() }
        catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
}

/// Yerevan City or Zovq, wherever products are picked: the recipe, the cart and the store screen.
struct ShopPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Picker("Магазин", selection: Binding(get: { model.shop }, set: { shop in Task { await model.selectShop(shop) } })) {
            ForEach(Shop.allCases) { shop in Text(shop.name).tag(shop) }
        }
        .pickerStyle(.segmented)
        .disabled(model.storeBusy || model.adjustingCart)
    }
}

struct AddressPicker: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Picker("Адрес доставки", selection: $model.addressID) {
            ForEach(model.addresses) { address in Text(address.label).tag(Optional(address.id)) }
        }
    }
}

struct StoreSignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var phone = ""
    @State private var code = ""
    @State private var codeSent = false
    @State private var email = ""
    @State private var password = ""
    @State private var rememberLogin = false
    @State private var working = false
    @State private var message = ""
    var presentedAsSheet = false

    var body: some View {
        Form {
            Section {
                Picker("Магазин", selection: Binding(get: { model.shop }, set: { choose($0) })) {
                    ForEach(Shop.allCases) { shop in Text(shop.name).tag(shop) }
                }
                .pickerStyle(.segmented)
                .disabled(working || model.storeBusy || model.adjustingCart)
            } footer: {
                Text("Подбор товаров и корзина работают с выбранным магазином.")
            }
            .listRowBackground(RecipeStyle.surface)
            Section {
                if model.storeConnected {
                    Label(model.storeAccountHint.isEmpty ? "Магазин подключён" : "Магазин подключён · " + model.storeAccountHint,
                          systemImage: "checkmark.circle")
                    Button("Выйти из магазина", role: .destructive) {
                        run { try await model.disconnectStore() }
                    }
                } else if model.storeBusy && !working {
                    ProgressView("Проверяю сохранённый вход…")
                } else if model.shop.usesPassword {
                    if model.storeUsesAccount, !model.storeNotice.isEmpty {
                        Button("Проверить сохранённый вход") {
                            run { try await model.reconnectStore() }
                        }
                        .disabled(working)
                    }
                    TextField("Почта в Zovq", text: $email)
                        .textContentType(.username).keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    SecureField("Пароль Zovq", text: $password)
                        .textContentType(.password)
                    if model.storeUsesAccount {
                        Toggle("Запомнить вход", isOn: $rememberLogin)
                    }
                    Button("Войти") { run {
                        try await model.confirmPassword(email: email.trimmed, password: password,
                                                        remember: model.storeUsesAccount && rememberLogin)
                        password = ""
                        if presentedAsSheet { dismiss() }
                    } }
                    .disabled(!email.contains("@") || password.isEmpty || working)
                    Link("Нет аккаунта Zovq? Зарегистрируйся на сайте", destination: URL(string: "https://zovq.am/ru/account/login")!)
                } else {
                    if codeSent {
                        TextField("Код из SMS", text: $code)
                            .textContentType(.oneTimeCode).keyboardType(.numberPad)
                        Button("Подтвердить") { run {
                            try await model.confirmSMS(phone.trimmed, code: code.trimmed)
                            code = ""
                            if presentedAsSheet { dismiss() }
                        } }
                        .disabled(code.count < 4 || code.count > 8 || working)
                        Button("Изменить номер") { codeSent = false; code = ""; message = "" }
                            .disabled(working)
                    } else {
                        if model.storeUsesAccount, !model.storeNotice.isEmpty {
                            Button("Проверить сохранённый вход") {
                                run { try await model.reconnectStore() }
                            }
                            .disabled(working)
                        }
                        TextField("+374XXXXXXXX", text: $phone)
                            .textContentType(.telephoneNumber).keyboardType(.phonePad)
                        Button("Запросить код") { run {
                            try await model.requestSMS(phone.trimmed)
                            codeSent = true
                            message = "Код отправлен. Введи его здесь."
                        } }
                        .disabled(phone.trimmed.isEmpty || working)
                    }
                }
                if working { ProgressView() }
                let notice = message.isEmpty ? model.storeNotice : message
                if !notice.isEmpty { Text(notice).foregroundStyle(.secondary) }
            } footer: {
                Text(footer)
            }
            .listRowBackground(RecipeStyle.surface)
            if model.account?.emailVerified == true && !codeSent {
                Section {
                    Button(model.storeDeviceOnly ? "Привязать к аккаунту SouPasta" : "Войти только на этом iPhone") {
                        run { await model.useDeviceStore(!model.storeDeviceOnly) }
                    }
                    .disabled(working || model.storeBusy)
                }
                .listRowBackground(RecipeStyle.surface)
            }
        }
        .scrollContentBackground(.hidden)
        .background(RecipeStyle.paper.ignoresSafeArea())
        .tint(RecipeStyle.accent)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .navigationTitle("Магазин")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presentedAsSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
    }

    private var footer: String {
        switch (model.shop, model.storeUsesAccount) {
        case (.yerevanCity, true):
            "При привязке вход в Yerevan City сохраняется в аккаунте SouPasta и доступен на других устройствах."
        case (.zovq, true):
            "С «Запомнить вход» вход в Zovq сохранится в аккаунте SouPasta и будет на других устройствах. Наличие Zovq показывает для адреса доставки по умолчанию."
        case (let shop, false):
            "Этот вход в \(shop.name) используется на текущем iPhone."
        }
    }

    private func choose(_ shop: Shop) {
        guard shop != model.shop else { return }
        codeSent = false
        code = ""
        password = ""
        run { await model.selectShop(shop) }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        working = true
        message = ""
        Task {
            defer { working = false }
            do { try await action() }
            catch { message = error.localizedDescription }
        }
    }
}

func money(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0))) + " ֏"
}
