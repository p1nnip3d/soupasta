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
                    if !model.storeConnected {
                        Text("Войди в Yerevan City по SMS, чтобы увидеть свою корзину.")
                        Button("Войти в Yerevan City", action: signIn)
                            .buttonStyle(StoreButtonStyle(prominent: true))
                        Button("Перейти к рецептам", action: browse)
                            .buttonStyle(StoreButtonStyle())
                    } else if model.addresses.isEmpty {
                        Text("Добавь адрес доставки в аккаунте магазина.")
                        Link("Открыть Yerevan City", destination: URL(string: "https://yerevan-city.am/")!)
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
    @State private var working = false
    @State private var message = ""
    var presentedAsSheet = false

    var body: some View {
        Form {
            Section {
                if model.storeConnected {
                    Label("Магазин подключён", systemImage: "checkmark.circle")
                    Button("Выйти из магазина", role: .destructive) {
                        run { try await model.disconnectStore() }
                    }
                } else if model.storeBusy && !working {
                    ProgressView("Проверяю сохранённый вход…")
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
                Text(model.storeUsesAccount
                     ? "При привязке вход в Yerevan City сохраняется в аккаунте SouPasta и доступен на других устройствах."
                     : "Этот вход в Yerevan City используется на текущем iPhone.")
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
        .navigationTitle("Yerevan City")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if presentedAsSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Закрыть") { dismiss() } }
            }
        }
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
