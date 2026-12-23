import QtQuick 6.2
import QtQuick.Controls 6.2
import QtQuick.Layouts 6.2
import QtQuick.Dialogs 6.2

ApplicationWindow {
    id: root
    width: 1440
    height: 900
    minimumWidth: 1050
    minimumHeight: 700
    visible: true
    title: "GLMoney · Finanse osobiste"
    color: "#f3f6f3"
    palette {
        window: "#f3f6f3"
        windowText: "#1f2d22"
        base: "white"
        alternateBase: "#f7faf7"
        text: "#1f2d22"
        button: "#edf3ed"
        buttonText: "#23412d"
        highlight: "#217346"
        highlightedText: "white"
        placeholderText: "#66776a"
    }

    property int page: 0
    property string ink: "#1f2d22"
    property string muted: "#526356"
    property string accent: "#217346"
    property var summary: ({income: 0, expenses: 0, balance: 0})
    property var rows: []
    property var categories: []
    property var expenses: []
    property var expenseTree: []
    property var expandedExpenseCategories: ({})
    property var payeeReportRows: []
    property var payeeReportDetails: []
    property int reportMode: 0
    property string dictionaryKind: "accounts"
    property var dictionaryRows: []
    property var accountRows: []
    property var payeeRows: []
    property var importSubcategoryRows: []
    property var transactionPayeeMatches: []
    property int transactionPayeeId: 0
    property var memberRows: []
    property var categoryRows: []
    property var subcategoryRows: []
    property var payeeEditSubcategories: []
    property int selectedCategoryId: 0

    function money(value) { return Number(value || 0).toFixed(2).replace(".", ",") + " zł" }
    function today() { return new Date().toISOString().slice(0, 10) }
    function isoDate(date) {
        var local = new Date(date.getTime() - date.getTimezoneOffset() * 60000)
        return local.toISOString().slice(0, 10)
    }
    function monthStart() { return today().slice(0, 7) + "-01" }
    function buildExpenseTree() {
        var grouped = {}
        for (var i = 0; i < expenses.length; ++i) {
            var item = expenses[i]
            var key = item.category
            if (!grouped[key]) grouped[key] = {name:key, amount:0, children:[]}
            grouped[key].amount += Number(item.amount)
            grouped[key].children.push(item)
        }
        var categories = Object.keys(grouped).map(function(key) { return grouped[key] })
        categories.sort(function(a,b) { return b.amount-a.amount })
        var flat = []
        for (var c = 0; c < categories.length; ++c) {
            var category = categories[c]
            var isOpen = !!expandedExpenseCategories[category.name]
            flat.push({type:"category", name:category.name, amount:category.amount, expanded:isOpen, count:category.children.length})
            if (isOpen) {
                category.children.sort(function(a,b) { return Number(b.amount)-Number(a.amount) })
                for (var j = 0; j < category.children.length; ++j)
                    flat.push({type:"subcategory", name:category.children[j].subcategory, amount:category.children[j].amount, parent:category.name})
            }
        }
        expenseTree = flat
    }
    function loadExpenseReport() {
        expenses = financeStore.expenseBreakdown(reportStart.text, reportEnd.text)
        buildExpenseTree()
    }
    function setReportRange(start, end) {
        reportStart.text = isoDate(start)
        reportEnd.text = isoDate(end)
        loadExpenseReport()
    }
    function periodBounds(period) {
        var now = new Date()
        var start, end
        if (period === "lastMonth") {
            start = new Date(now.getFullYear(), now.getMonth() - 1, 1)
            end = new Date(now.getFullYear(), now.getMonth(), 0)
        } else if (period === "lastQuarter") {
            var currentQuarterStart = Math.floor(now.getMonth() / 3) * 3
            end = new Date(now.getFullYear(), currentQuarterStart, 0)
            start = new Date(end.getFullYear(), end.getMonth() - 2, 1)
        } else if (period === "thisMonth") {
            start = new Date(now.getFullYear(), now.getMonth(), 1)
            end = now
        } else {
            start = new Date(now.getFullYear(), 0, 1)
            end = now
        }
        return [start, end]
    }
    function chooseReportPeriod(period) {
        var range = periodBounds(period)
        expandedExpenseCategories = ({})
        setReportRange(range[0], range[1])
    }
    function chooseTransactionPeriod(period) {
        var range = periodBounds(period)
        startDate.text = isoDate(range[0])
        endDate.text = isoDate(range[1])
        rows = financeStore.transactions(startDate.text, endDate.text, filterAccount.currentValue || 0)
    }
    function toggleExpenseCategory(name) {
        var next = Object.assign({}, expandedExpenseCategories)
        next[name] = !next[name]
        expandedExpenseCategories = next
        buildExpenseTree()
    }
    function reload() {
        accountRows = financeStore.dictionary("accounts")
        payeeRows = financeStore.dictionary("payees")
        memberRows = financeStore.dictionary("members")
        categoryRows = financeStore.dictionary("categories")
        summary = financeStore.monthlySummary(new Date().getFullYear(), new Date().getMonth() + 1)
        rows = financeStore.transactions(monthStart(), today(), 0)
        expenses = financeStore.expenseBreakdown(monthStart(), today())
        buildExpenseTree()
        dictionaryRows = financeStore.dictionary(dictionaryKind === "payees" ? "payeesAll" : dictionaryKind)
    }
    function loadSubcategories(categoryId) {
        selectedCategoryId = categoryId
        subcategoryRows = financeStore.dictionary("subcategories", categoryId)
    }
    function searchTransactionPayees(query) {
        var prefix = String(query || "").trim().toLocaleLowerCase()
        var matches = []
        for (var i = 0; i < payeeRows.length; ++i) {
            var payee = payeeRows[i]
            if (!prefix || String(payee.name).toLocaleLowerCase().indexOf(prefix) === 0)
                matches.push(payee)
        }
        transactionPayeeMatches = matches.slice(0, 12)
    }
    function chooseTransactionPayee(payee) {
        transactionPayeeId = Number(payee.id)
        transactionPayeeSearch.text = payee.name
        transactionPayeeSuggestions.close()
    }
    function refreshDictionary() { dictionaryRows = financeStore.dictionary(dictionaryKind === "payees" ? "payeesAll" : dictionaryKind) }
    function dictionaryIndex(items, id) {
        for (var i = 0; i < items.length; ++i) if (Number(items[i].id) === Number(id)) return i
        return -1
    }
    function importRowsData() {
        var result = []
        for (var i = 0; i < importRows.count; ++i) result.push(importRows.get(i))
        return result
    }
    function openPayeeEditor(payeeId) {
        var details = financeStore.payeeDetails(payeeId)
        payeeEditId = payeeId
        payeeEditName.text = details.name || ""
        payeeEditDescription.text = details.description || ""
        payeeVisibleSwitch.checked = details.visible
        var categoryIndex = -1
        for (var i = 0; i < categoryRows.length; ++i)
            if (Number(categoryRows[i].id) === Number(details.categoryId)) { categoryIndex = i; break }
        payeeEditCategory.currentIndex = categoryIndex
        payeeEditSubcategories = financeStore.dictionary("subcategories", details.categoryId || 0)
        var subcategoryIndex = -1
        for (var j = 0; j < payeeEditSubcategories.length; ++j)
            if (Number(payeeEditSubcategories[j].id) === Number(details.subcategoryId)) { subcategoryIndex = j; break }
        payeeEditSubcategory.currentIndex = subcategoryIndex
        payeeEditError.text = ""
        payeeEditDialog.open()
    }

    Component.onCompleted: reload()
    Connections {
        target: financeStore
        function onConnectedChanged() { root.reload() }
        function onTransactionsChanged() { root.reload() }
        function onDictionariesChanged() { root.reload() }
    }

    Rectangle {
        width: 244; height: parent.height; color: "#185c37"
        Rectangle { width: 1; height: parent.height; anchors.right: parent.right; color: "#dfe8df" }
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 0
            RowLayout { Layout.fillWidth: true; Layout.bottomMargin: 38; spacing: 11
                Rectangle { width: 38; height: 38; radius: 12; color: accent; Text { anchors.centerIn: parent; text: "G"; color: "white"; font.pixelSize: 22; font.bold: true } }
                Column { spacing: 1; Text { text: "GLMoney"; color: "white"; font.pixelSize: 18; font.bold: true }
                Text { text: "TWOJE FINANSE"; color: "#d3e2d5"; font.pixelSize: 9; font.letterSpacing: 1.4 } }
            }
            Text { text: "MENU GŁÓWNE"; color: "#c2d7c7"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.2; Layout.bottomMargin: 12 }
            Repeater {
                model: [{label:"Przegląd", symbol:"◫"},{label:"Transakcje", symbol:"⇄"},{label:"Planowanie", symbol:"◎"},{label:"Raporty", symbol:"▥"},{label:"Słowniki", symbol:"▦"}]
                delegate: Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 44; Layout.bottomMargin: 5; radius: 10
                    color: root.page === index ? "#2c7a4b" : "transparent"
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 12; spacing: 12
                        Text { text: modelData.symbol; color: root.page === index ? "white" : "#c2d7c7"; font.pixelSize: 18; Layout.preferredWidth: 20 }
                        Text { text: modelData.label; color: root.page === index ? "white" : "#e0ece2"; font.pixelSize: 13; font.weight: root.page === index ? Font.DemiBold : Font.Normal }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.page = index }
                }
            }
            Item { Layout.fillHeight: true }
            Button {
                Layout.fillWidth: true; Layout.preferredHeight: 40; Layout.bottomMargin: 12
                text: "⚙  Ustawienia"
                onClicked: settingsWindow.show()
            }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 100; radius: 12; color: "#246b43"; Layout.bottomMargin: 15
                Column { anchors.fill: parent; anchors.margins: 13; spacing: 7
                    Text { text: "Połączenie z bazą"; color: "white"; font.pixelSize: 12; font.bold: true }
                    Text { text: financeStore.status; color: financeStore.connected ? "#d8f0df" : "#ffe0ae"; font.pixelSize: 10; wrapMode: Text.WordWrap; width: parent.width }
                }
            }
            RowLayout { Layout.fillWidth: true; spacing: 10
                Rectangle { width: 34; height: 34; radius: 17; color: "#2c7a4b"; Text { anchors.centerIn: parent; text: "B"; color: "white"; font.bold: true } }
                Column { spacing: 2; Text { text: "GLMoney"; color: "white"; font.pixelSize: 12; font.bold: true }
                Text { text: "Lokalna baza SQLite"; color: "#c2d7c7"; font.pixelSize: 10 } }
            }
        }
    }

    ColumnLayout {
        anchors.left: parent.left; anchors.right: parent.right
        anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.margins: 30; anchors.leftMargin: 290; spacing: 20
        RowLayout {
            Layout.fillWidth: true
            Column { spacing: 5
                Text { text: ["Przegląd finansów", "Transakcje", "Planowanie budżetu", "Raporty", "Słowniki"][root.page]; color: ink; font.pixelSize: 26; font.bold: true }
                Text { text: ["Podsumowanie bieżącego miesiąca i ostatnich operacji.", "Zapisuj i przeglądaj operacje z bazy GLMoney.", "Plany wydatków dla wybranego miesiąca.", "Analiza wydatków według kategorii.", "Konta, kontrahenci i kategorie używane przy transakcjach."][root.page]; color: muted; font.pixelSize: 13 }
            }
            Item { Layout.fillWidth: true }
            Button {
                visible: !financeStore.connected
                text: "Połącz bazę"; Layout.preferredHeight: 42
                onClicked: connectDialog.open()
            }
            Button { visible: root.page===1 && financeStore.connected; text: "Import CSV"; Layout.preferredHeight: 42; onClicked: csvOpen.open() }
            Button { visible: root.page===1 && financeStore.connected; text: "Eksport CSV"; Layout.preferredHeight: 42; onClicked: csvSave.open() }
            Button {
                visible: root.page === 1 && financeStore.connected
                text: "Transfer między kontami"; Layout.preferredHeight: 42
                onClicked: transferDialog.open()
            }
            Button {
                visible: root.page === 0 || root.page === 1
                text: "+  Dodaj transakcję"; Layout.preferredHeight: 42
                background: Rectangle { radius: 9; color: accent }
                contentItem: Text { text: parent.text; color: "white"; font.pixelSize: 12; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; leftPadding: 16; rightPadding: 16 }
                onClicked: financeStore.connected ? transactionDialog.open() : connectDialog.open()
            }
        }

        RowLayout {
            visible: root.page === 0
            Layout.fillWidth: true; spacing: 15
            Repeater {
                model: [
                    {title:"SALDO MIESIĘCZNE", value:root.money(root.summary.balance), note:"Przychody minus wydatki", color:"#217346"},
                    {title:"PRZYCHODY", value:root.money(root.summary.income), note:"W bieżącym miesiącu", color:"#217346"},
                    {title:"WYDATKI", value:root.money(root.summary.expenses), note:"W bieżącym miesiącu", color:"#e27b58"}
                ]
                delegate: Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 125; radius: 13; color: "white"; border.color: "#dfe8df"
                    ColumnLayout { anchors.fill: parent; anchors.margins: 18; spacing: 8
                        Text { text: modelData.title; color: muted; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1 }
                        Text { text: modelData.value; color: ink; font.pixelSize: 23; font.bold: true }
                        Text { text: modelData.note; color: modelData.color; font.pixelSize: 10 }
                    }
                }
            }
        }

        Rectangle {
            visible: root.page === 0
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 13; color: "white"; border.color: "#dfe8df"
            ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 12
                RowLayout { Layout.fillWidth: true
                    Column { spacing: 3; Text { text: "Ostatnie transakcje"; color: ink; font.pixelSize: 15; font.bold: true }
                Text { text: "Dane z bieżącego miesiąca"; color: muted; font.pixelSize: 10 } }
                    Item { Layout.fillWidth: true }
                    Button { text: "Pokaż wszystkie →"; flat: true; onClicked: root.page = 1 }
                }
                ScrollView {
                    id: reportResultsScroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: availableWidth
                    contentHeight: reportResultsColumn.implicitHeight
                    ScrollBar.vertical.policy: ScrollBar.AsNeeded
                    ColumnLayout { id: reportResultsColumn; width: reportResultsScroll.availableWidth; spacing: 8
                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
                Repeater {
                    model: root.rows.slice(0, 8)
                    delegate: RowLayout { Layout.fillWidth: true; Layout.preferredHeight: 45; spacing: 12
                        Text { text: modelData.date; color: muted; font.pixelSize: 10; Layout.preferredWidth: 82 }
                        Column { Layout.fillWidth: true; spacing: 3
                            Text { text: modelData.payee || "Bez kontrahenta"; color: ink; font.pixelSize: 12; font.bold: true }
                            Text { text: [modelData.account, modelData.category, modelData.subcategory].filter(Boolean).join(" · "); color: muted; font.pixelSize: 10 }
                        }
                        Text { text: root.money(modelData.amount); color: modelData.income ? "#217346" : "#b34b4b"; font.pixelSize: 12; font.bold: true }
                    }
                }
                Item { Layout.fillHeight: true }
                Text { visible: !financeStore.connected; text: "Wskaż istniejący plik data_budzet.db. ModernGUI korzysta z tej samej bazy co GLMoney."; color: "#854f18"; font.pixelSize: 12; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            }
        }

        Rectangle {
            visible: root.page === 1
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 13; color: "white"; border.color: "#dfe8df"
            ColumnLayout { anchors.fill: parent; anchors.margins: 18; spacing: 12
                RowLayout { Layout.fillWidth: true
                    TextField { id: startDate; text: root.monthStart(); placeholderText: "Od (RRRR-MM-DD)"; Layout.preferredWidth: 160 }
                    TextField { id: endDate; text: root.today(); placeholderText: "Do (RRRR-MM-DD)"; Layout.preferredWidth: 160 }
                    ComboBox { id: filterAccount; Layout.preferredWidth: 210; model: root.accountRows; textRole: "name"; valueRole: "id"; displayText: currentIndex < 0 ? "Wszystkie konta" : currentText; onActivated: root.rows = financeStore.transactions(startDate.text, endDate.text, currentValue || 0) }
                    Button { text: "Filtruj"; onClicked: root.rows = financeStore.transactions(startDate.text, endDate.text, filterAccount.currentValue || 0) }
                    Item { Layout.fillWidth: true }
                    Label { text: root.rows.length + " operacji"; color: muted }
                }
                RowLayout { Layout.fillWidth: true; Layout.preferredHeight: 34; spacing: 8
                    Label { text: "Szybki zakres:"; color: muted; font.pixelSize: 11 }
                    Button { text: "Ostatni miesiąc"; onClicked: root.chooseTransactionPeriod("lastMonth") }
                    Button { text: "Bieżący miesiąc"; onClicked: root.chooseTransactionPeriod("thisMonth") }
                    Button { text: "Ostatni kwartał"; onClicked: root.chooseTransactionPeriod("lastQuarter") }
                    Item { Layout.fillWidth: true }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
                RowLayout { Layout.fillWidth: true; Layout.preferredHeight: 28
                    Repeater { model: [{label:"Data",width:90},{label:"Kontrahent",width:170},{label:"Kategoria",width:160},{label:"Centrum kosztów",width:150},{label:"Konto",width:130},{label:"Kwota",width:110},{label:"Notatka",width:200}]
                        delegate: Text { text: modelData.label; color: muted; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: modelData.width }
                    }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
                ScrollView { Layout.fillWidth: true; Layout.fillHeight: true; clip: true
                    Column { width: parent.width; spacing: 1
                        Repeater { model: root.rows
                            delegate: Rectangle { width: parent.width; height: 48; color: index % 2 ? "#f7faf7" : "white"
                                RowLayout { anchors.fill: parent; spacing: 8
                                    Text { text: modelData.date; color: ink; font.pixelSize: 12; Layout.preferredWidth: 90 }
                                    Text { text: modelData.payee || "—"; color: ink; font.pixelSize: 12; elide: Text.ElideRight; Layout.preferredWidth: 170 }
                                    Text { text: [modelData.category,modelData.subcategory].filter(Boolean).join(" · ") || "—"; color: muted; font.pixelSize: 12; elide: Text.ElideRight; Layout.preferredWidth: 160 }
                                    Text { text: modelData.member || "—"; color: muted; font.pixelSize: 12; elide: Text.ElideRight; Layout.preferredWidth: 150 }
                                    Text { text: modelData.account || "—"; color: muted; font.pixelSize: 12; elide: Text.ElideRight; Layout.preferredWidth: 130 }
                                    Text { text: root.money(modelData.amount); color: modelData.income ? "#217346" : "#b34b4b"; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 110 }
                                    Text { text: modelData.note || ""; color: muted; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            visible: root.page === 2
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 13; color: "white"; border.color: "#dfe8df"
            ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 14
                RowLayout { Layout.fillWidth: true
                    TextField { id: budgetMonth; text: root.today().slice(0,7); placeholderText: "Miesiąc (RRRR-MM)"; Layout.preferredWidth: 180 }
                    TextField { id: budgetIncome; placeholderText: "Planowany dochód"; Layout.preferredWidth: 180 }
                    Button { text: "Wczytaj plan"; onClicked: { var b = financeStore.budget(budgetMonth.text); budgetIncome.text = b.income || ""; budgetRows = b.items || [] } }
                    Button { text: "Zapisz plan"; onClicked: { var e = financeStore.saveBudget(budgetMonth.text, Number(budgetIncome.text.replace(",",".")), budgetRows); budgetError.text = e; if (!e) budgetMessage.text = "Plan zapisany" } }
                    Item { Layout.fillWidth: true }
                }
                Label { id: budgetMessage; text: "Kategorie budżetu korzystają ze słowników GLMoney."; color: muted; font.pixelSize: 11 }
                RowLayout { Layout.fillWidth: true
                    ComboBox { id: budgetCategory; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id" }
                    TextField { id: budgetAmount; placeholderText: "Kwota stała"; Layout.preferredWidth: 150 }
                    Button { text: "Dodaj kategorię"; onClicked: { if (budgetCategory.currentIndex >= 0) { var next = budgetRows.slice(); next.push({categoryId:budgetCategory.currentValue, name:budgetCategory.currentText, amount:Number(budgetAmount.text.replace(",","."))}); budgetRows=next; budgetAmount.clear() } } }
                }
                RowLayout { Layout.fillWidth: true
                    TextField { id: oneOffName; placeholderText: "Wydatek jednorazowy"; Layout.fillWidth: true }
                    TextField { id: oneOffAmount; placeholderText: "Kwota"; Layout.preferredWidth: 130 }
                    ComboBox { id: oneOffCategory; Layout.preferredWidth: 190; model: root.categoryRows; textRole: "name"; valueRole: "id" }
                    Button { text: "Dodaj jednorazowy"; onClicked: { var next=budgetRows.slice(); next.push({categoryId:oneOffCategory.currentValue,name:oneOffName.text,amount:Number(oneOffAmount.text.replace(",",".")),oneOff:true}); budgetRows=next; oneOffName.clear(); oneOffAmount.clear() } }
                }
                Label { id: budgetError; text: ""; color: "#b54545"; wrapMode: Text.WordWrap }
                Repeater { model: budgetRows
                    delegate: Rectangle { Layout.fillWidth: true; height: 42; radius: 7; color: "#f0f5f0"
                        RowLayout { anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                            Text { text: modelData.oneOff ? "Jednorazowy · " + modelData.name : modelData.name; color: ink; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: root.money(modelData.amount); color: ink; font.pixelSize: 11; font.bold: true }
                            Button { text: "Usuń"; flat: true; onClicked: { var next=budgetRows.slice(); next.splice(index,1); budgetRows=next } }
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }

        Rectangle {
            visible: root.page === 3
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 13; color: "white"; border.color: "#dfe8df"
            ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 14
                RowLayout { Layout.fillWidth: true
                    ComboBox { id: reportType; model: ["Wydatki według kategorii", "Raport kontrahenta"]; onActivated: root.reportMode=currentIndex }
                    ComboBox { id: reportPayee; visible: root.reportMode===1; model: root.payeeRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz kontrahenta" : currentText }
                    TextField { id: reportStart; text: root.monthStart(); placeholderText: "Od (RRRR-MM-DD)"; Layout.preferredWidth: 160 }
                    TextField { id: reportEnd; text: root.today(); placeholderText: "Do (RRRR-MM-DD)"; Layout.preferredWidth: 160 }
                    Button { text: "Generuj raport"; onClicked: { if (root.reportMode===0) root.loadExpenseReport(); else { root.payeeReportRows=financeStore.payeeMonthlyReport(reportPayee.currentValue, reportStart.text, reportEnd.text); root.payeeReportDetails=financeStore.payeeTransactionReport(reportPayee.currentValue, reportStart.text, reportEnd.text) } } }
                    Item { Layout.fillWidth: true }
                    Label { visible: root.reportMode===0; text: "Razem: " + root.money(root.expenses.reduce((sum,item)=>sum+Number(item.amount),0)); color: ink; font.bold: true }
                }
                RowLayout { visible: root.reportMode===0; Layout.fillWidth: true; spacing: 8
                    Button { text: "Ostatni miesiąc"; onClicked: root.chooseReportPeriod("lastMonth") }
                    Button { text: "Ostatni kwartał"; onClicked: root.chooseReportPeriod("lastQuarter") }
                    Button { text: "Bieżący miesiąc"; onClicked: root.chooseReportPeriod("thisMonth") }
                    Button { text: "Bieżący rok"; onClicked: root.chooseReportPeriod("thisYear") }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
                Label { visible: root.reportMode===1; text: "Sumy miesięczne"; color: ink; font.pixelSize: 14; font.bold: true; Layout.topMargin: 5 }
                Repeater { visible: root.reportMode===1; model: root.payeeReportRows
                    delegate: Rectangle { Layout.fillWidth: true; height: 46; radius: 7; color: index % 2 ? "#f2f6f2" : "#e8f1e9"
                        RowLayout { anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12; spacing: 10
                            Text { text: modelData.month; color: ink; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 100 }
                            Text { text: "Przychody: " + root.money(modelData.income); color: "#217346"; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: "Wydatki: " + root.money(modelData.expenses); color: "#a74343"; font.pixelSize: 11; Layout.fillWidth: true }
                            Text { text: "Saldo: " + root.money(modelData.balance); color: ink; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 170; horizontalAlignment: Text.AlignRight }
                        }
                    }
                }
                Label { visible: root.reportMode===1; text: "Szczegóły transakcji"; color: ink; font.pixelSize: 14; font.bold: true; Layout.topMargin: 10 }
                RowLayout { visible: root.reportMode===1; Layout.fillWidth: true; Layout.preferredHeight: 28
                    Text { text: "Data"; color: muted; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 110 }
                    Text { text: "Kategoria / podkategoria"; color: muted; font.pixelSize: 10; font.bold: true; Layout.fillWidth: true }
                    Text { text: "Kwota"; color: muted; font.pixelSize: 10; font.bold: true; Layout.preferredWidth: 140; horizontalAlignment: Text.AlignRight }
                }
                Repeater { visible: root.reportMode===1; model: root.payeeReportDetails
                    delegate: Rectangle { Layout.fillWidth: true; height: 42; color: index % 2 ? "#f7faf7" : "white"
                        RowLayout { anchors.fill: parent; spacing: 10
                            Text { text: modelData.date; color: ink; font.pixelSize: 12; Layout.preferredWidth: 110 }
                            ColumnLayout { spacing: 1; Layout.fillWidth: true
                                Text { text: modelData.category || "Bez kategorii"; color: ink; font.pixelSize: 11; font.bold: true }
                                Text { text: modelData.subcategory || "Bez podkategorii"; color: muted; font.pixelSize: 11 }
                            }
                            Text { text: root.money(modelData.amount); color: Number(modelData.amount)>=0 ? "#217346" : "#a74343"; font.pixelSize: 12; font.bold: true; Layout.preferredWidth: 140; horizontalAlignment: Text.AlignRight }
                        }
                    }
                }
                RowLayout { visible: root.reportMode===0; Layout.fillWidth: true; Layout.preferredHeight: 30; spacing: 10
                    Text { text: "Kategoria / podkategoria"; color: muted; font.pixelSize: 10; font.bold: true; Layout.fillWidth: true }
                    Text { text: "Wydatki"; color: muted; font.pixelSize: 10; font.bold: true; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 140 }
                }
                Repeater { visible: root.reportMode===0; model: root.expenseTree
                    delegate: Rectangle {
                        Layout.fillWidth: true; Layout.preferredHeight: modelData.type==="category" ? 46 : 38
                        radius: 7
                        color: modelData.type==="category" ? "#e8f1e9" : "transparent"
                        RowLayout { anchors.fill: parent; anchors.leftMargin: modelData.type==="subcategory" ? 35 : 12; anchors.rightMargin: 12; spacing: 10
                            Text { visible: modelData.type==="category"; text: modelData.expanded ? "⌄" : "›"; color: accent; font.pixelSize: 17; Layout.preferredWidth: 12 }
                            Rectangle { visible: modelData.type==="subcategory"; width: 7; height: 7; radius: 4; color: "#8ca38e" }
                            Text { text: root.reportMode===0 ? modelData.name : modelData.month; color: modelData.type==="category" ? ink : "#586b5c"; font.pixelSize: modelData.type==="category" ? 12 : 11; font.bold: modelData.type==="category"; Layout.fillWidth: true }
                            Text { visible: modelData.type==="category"; text: modelData.count + " podkategorii"; color: muted; font.pixelSize: 10 }
                            Text { text: root.money(root.reportMode===0 ? modelData.amount : modelData.balance); color: ink; font.pixelSize: 12; font.bold: modelData.type==="category" || root.reportMode===1; Layout.preferredWidth: 140; horizontalAlignment: Text.AlignRight }
                        }
                        MouseArea { anchors.fill: parent; enabled: root.reportMode===0 && modelData.type==="category"; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: root.toggleExpenseCategory(modelData.name) }
                    }
                }
                Label { visible: root.reportMode===0 && root.expenseTree.length===0 || root.reportMode===1 && root.payeeReportRows.length===0 && root.payeeReportDetails.length===0; text: financeStore.connected ? "Brak danych raportu w wybranym zakresie." : "Połącz bazę danych, aby wygenerować raport."; color: muted }
                    }
                }
            }
        }

        Rectangle {
            visible: root.page === 4
            Layout.fillWidth: true; Layout.fillHeight: true; radius: 13; color: "white"; border.color: "#dfe8df"
            ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 14
                RowLayout { Layout.fillWidth: true
                    Repeater { model: [{label:"Konta",kind:"accounts"},{label:"Kontrahenci",kind:"payees"},{label:"Centra kosztów",kind:"members"},{label:"Kategorie",kind:"categories"},{label:"Podkategorie",kind:"subcategories"}]
                        delegate: Button { text: modelData.label; highlighted: root.dictionaryKind===modelData.kind; onClicked: { root.dictionaryKind=modelData.kind; root.refreshDictionary() } }
                    }
                    Item { Layout.fillWidth: true }
                }
                RowLayout { Layout.fillWidth: true
                    TextField { id: dictionaryName; placeholderText: "Nazwa"; Layout.fillWidth: true }
                    TextField { id: dictionaryDescription; visible: root.dictionaryKind === "accounts" || root.dictionaryKind === "payees"; placeholderText: "Opis"; Layout.fillWidth: true }
                    ComboBox { id: dictionaryParent; visible: root.dictionaryKind === "subcategories" || root.dictionaryKind === "payees"; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id"; onActivated: root.loadSubcategories(currentValue) }
                    ComboBox { id: dictionarySubcategory; visible: root.dictionaryKind === "subcategories" || root.dictionaryKind === "payees"; Layout.fillWidth: true; model: root.subcategoryRows; textRole: "name"; valueRole: "id" }
                    Button { text: "Dodaj"; onClicked: { var parent = root.dictionaryKind === "subcategories" ? dictionaryParent.currentValue : (root.dictionaryKind === "payees" ? dictionarySubcategory.currentValue : 0); var error = financeStore.addDictionaryEntry(root.dictionaryKind,dictionaryName.text,dictionaryDescription.text,parent); dictionaryError.text=error; if (!error) { dictionaryName.clear(); dictionaryDescription.clear(); root.refreshDictionary() } } }
                }
                Label { id: dictionaryError; text: ""; visible: text.length>0; color: "#b54545"; wrapMode: Text.WordWrap }
                Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
                ListView {
                    id: dictionaryList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 2
                    model: root.dictionaryRows
                    delegate: Rectangle {
                        width: dictionaryList.width
                        height: 48
                        radius: 5
                        property bool hovered: false
                        color: hovered ? "#e4f2e7" : (index % 2 ? "#f7faf7" : "white")
                        RowLayout { anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8; spacing: 10
                            Rectangle { width: 28; height: 28; radius: 8; color: "#e2f0d9"; Text { anchors.centerIn: parent; text: "•"; color: accent } }
                            Column { Layout.fillWidth: true; spacing: 3
                                Text { text: modelData.name; color: ink; font.pixelSize: 12; font.bold: root.dictionaryKind === "payees" }
                                Text { visible: root.dictionaryKind === "payees"; text: "Podpowiedź: " + (modelData.subcategory || "brak") + (modelData.visible ? "" : " · Ukryty"); color: modelData.visible ? muted : "#854f18"; font.pixelSize: 10 }
                            }
                            Text { text: "#" + modelData.id; color: muted; font.pixelSize: 10 }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.dictionaryKind === "payees"
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onEntered: parent.hovered = true
                            onExited: parent.hovered = false
                            onClicked: root.openPayeeEditor(modelData.id)
                        }
                    }
                }
                Label { visible: !financeStore.connected; text: "Wskaż bazę GLMoney, aby dodać i przeglądać słowniki."; color: "#854f18" }
            }
        }
    }

    property var budgetRows: []
    property int payeeEditId: 0

    Dialog {
        id: payeeEditDialog
        title: "Edytuj kontrahenta"
        modal: true
        anchors.centerIn: parent
        width: 520
        standardButtons: Dialog.NoButton
        contentItem: ColumnLayout { spacing: 12
            Label { text: "Domyślna podkategoria będzie podpowiadana przy wyborze tego kontrahenta."; color: muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            Label { text: "Nazwa kontrahenta"; color: ink; font.pixelSize: 11; font.bold: true }
            TextField { id: payeeEditName; readOnly: true; Layout.fillWidth: true }
            Label { text: "Opis"; color: ink; font.pixelSize: 11; font.bold: true }
            TextArea { id: payeeEditDescription; readOnly: true; Layout.fillWidth: true; Layout.preferredHeight: 64; wrapMode: TextArea.Wrap }
            RowLayout { Layout.fillWidth: true
                Label { text: "Widoczny na pozostałych listach"; color: ink; font.pixelSize: 11; font.bold: true; Layout.fillWidth: true }
                Switch { id: payeeVisibleSwitch; text: checked ? "Tak" : "Nie"; checked: true }
            }
            Label { text: "Kategoria sugerowanego kosztu"; color: ink; font.pixelSize: 11; font.bold: true }
            ComboBox { id: payeeEditCategory; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id"; displayText: currentIndex < 0 ? "Wybierz kategorię" : currentText
                onActivated: { root.payeeEditSubcategories = financeStore.dictionary("subcategories", currentValue); payeeEditSubcategory.currentIndex = -1 }
            }
            ComboBox { id: payeeEditSubcategory; Layout.fillWidth: true; model: root.payeeEditSubcategories; textRole: "name"; valueRole: "id"; displayText: currentIndex < 0 ? "Wybierz podkategorię" : currentText }
            Label { id: payeeEditError; text: ""; visible: text.length > 0; color: "#b54545"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: payeeEditDialog.close() }
                Button { text: "Zapisz"; highlighted: true; onClicked: { payeeEditError.text = financeStore.updatePayeeSuggestion(root.payeeEditId, payeeEditSubcategory.currentValue, payeeVisibleSwitch.checked); if (!payeeEditError.text) { root.reload(); payeeEditDialog.close() } } }
            }
        }
    }

    FileDialog {
        id: databaseFileDialog
        title: "Wybierz bazę GLMoney"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Baza SQLite (*.db *.sqlite *.sqlite3)", "Wszystkie pliki (*)"]
        onAccepted: settingsPath.text = String(selectedFile)
    }

    ApplicationWindow {
        id: settingsWindow
        width: 660
        height: 480
        minimumWidth: 600
        minimumHeight: 430
        title: "GLMoney · Ustawienia"
        color: "#f3f6f3"
        palette {
            window: "#f3f6f3"
            windowText: "#1f2d22"
            base: "white"
            alternateBase: "#f7faf7"
            text: "#1f2d22"
            button: "#edf3ed"
            buttonText: "#23412d"
            highlight: "#217346"
            highlightedText: "white"
            placeholderText: "#66776a"
        }
        modality: Qt.ApplicationModal
        flags: Qt.Dialog
        onVisibleChanged: if (visible && financeStore.databasePath.length > 0) settingsPath.text = financeStore.databasePath

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 28
            spacing: 18
            RowLayout { Layout.fillWidth: true; spacing: 12
                Rectangle { width: 42; height: 42; radius: 12; color: "#e2f0d9"; Text { anchors.centerIn: parent; text: "⚙"; color: accent; font.pixelSize: 22 } }
                Column { spacing: 3
                    Text { text: "Ustawienia połączenia"; color: ink; font.pixelSize: 21; font.bold: true }
                    Text { text: "Wybierz plik SQLite używany przez GLMoney."; color: muted; font.pixelSize: 12 }
                }
                Item { Layout.fillWidth: true }
                Button { text: "×"; flat: true; onClicked: settingsWindow.hide() }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: "#dfe8df" }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 112; radius: 12
                color: financeStore.connected ? "#e2f0d9" : "#fff6e9"
                ColumnLayout { anchors.fill: parent; anchors.margins: 16; spacing: 6
                    Text { text: "AKTUALNY STAN"; color: muted; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1.1 }
                    Text { text: financeStore.connected ? "Połączono" : "Brak połączenia"; color: financeStore.connected ? "#217346" : "#ac6b25"; font.pixelSize: 15; font.bold: true }
                    Text { text: financeStore.status; color: ink; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                }
            }
            Text { text: "PLIK BAZY DANYCH"; color: muted; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1 }
            RowLayout { Layout.fillWidth: true; spacing: 8
                TextField { id: settingsPath; Layout.fillWidth: true; placeholderText: "Wskaż plik data_budzet.db"; selectByMouse: true }
                Button { text: "Wybierz plik…"; onClicked: databaseFileDialog.open() }
            }
            Label { id: settingsError; text: ""; visible: text.length > 0; color: "#b54545"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            Item { Layout.fillHeight: true }
            RowLayout { Layout.fillWidth: true
                Label { text: "Ścieżka zapisywana dla ModernGUI; GLMoney zachowuje dotychczasową konfigurację."; color: muted; font.pixelSize: 10; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: settingsWindow.hide() }
                Button {
                    text: "Połącz z bazą"; highlighted: true
                    onClicked: {
                        if (financeStore.connectDatabase(settingsPath.text.trim())) {
                            settingsError.text = ""
                            root.reload()
                            settingsWindow.hide()
                        } else settingsError.text = financeStore.status
                    }
                }
            }
        }
    }

    Dialog {
        id: connectDialog
        title: "Połącz z bazą danych GLMoney"
        modal: true
        anchors.centerIn: parent
        width: 560
        standardButtons: Dialog.NoButton
        contentItem: ColumnLayout { spacing: 12
            Label { text: "Wybierz istniejący plik SQLite używany przez GLMoney."; color: muted; wrapMode: Text.WordWrap }
            TextField { id: databasePath; Layout.fillWidth: true; text: "./data_budzet.db"; placeholderText: "/ścieżka/do/data_budzet.db" }
            Label { id: connectionError; text: ""; visible: text.length>0; color: "#b54545"; wrapMode: Text.WordWrap }
            RowLayout { Layout.fillWidth: true; Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: connectDialog.close() }
                Button { text: "Połącz"; onClicked: { if (financeStore.connectDatabase(databasePath.text)) { connectDialog.close(); root.reload() } else connectionError.text = financeStore.status } } }
        }
    }

    FileDialog {
        id: csvOpen
        title: "Wybierz plik transakcji CSV"
        fileMode: FileDialog.OpenFile
        nameFilters: ["Pliki CSV (*.csv)", "Wszystkie pliki (*)"]
        onAccepted: {
            importPath.text=String(selectedFile)
            var preview=financeStore.previewCsv(importPath.text)
            importError.text=preview.error || ""
            importRows.clear()
            var allSubs=financeStore.dictionary("subcategoriesAll")
            root.importSubcategoryRows=[]
            for (var s=0; s<allSubs.length; ++s) root.importSubcategoryRows.push({id:allSubs[s].id, name:allSubs[s].category+" / "+allSubs[s].name})
            var defaultPayee=root.payeeRows.length ? root.payeeRows[0] : null
            var defaultMember=root.memberRows.length ? root.memberRows[0] : null
            var defaultSubcategory=root.importSubcategoryRows.length ? root.importSubcategoryRows[0] : null
            for (var i=0; i<(preview.rows||[]).length; ++i) {
                var row=preview.rows[i]
                var suggested=defaultPayee ? Number(defaultPayee.subcategoryId) : 0
                if (!suggested && defaultSubcategory) suggested=Number(defaultSubcategory.id)
                importRows.append({date:row.date, description:row.description, amount:row.amount,
                    payeeId:defaultPayee ? Number(defaultPayee.id) : 0,
                    memberId:defaultMember ? Number(defaultMember.id) : 0,
                    subcategoryId:suggested, note:"", include:true})
            }
            importDialog.open()
        }
    }
    FileDialog {
        id: csvSave
        title: "Zapisz eksport GLMoney CSV"
        fileMode: FileDialog.SaveFile
        defaultSuffix: "csv"
        nameFilters: ["Pliki CSV (*.csv)"]
        onAccepted: { var result=financeStore.exportCsv(String(selectedFile),startDate.text,endDate.text,filterAccount.currentValue||0); csvMessage.text=result || "Eksport zapisany."; csvMessageDialog.open() }
    }
    Dialog { id: csvMessageDialog; title: "Eksport CSV"; modal: true; anchors.centerIn: parent; standardButtons: Dialog.Ok; contentItem: Label { id: csvMessage; text: ""; wrapMode: Text.WordWrap } }
    Dialog {
        id: importDialog
        title: "Import transakcji CSV"
        modal: true
        anchors.centerIn: parent
        width: Math.min(root.width - 48, 1080)
        height: Math.min(root.height - 48, 720)
        standardButtons: Dialog.NoButton
        contentItem: ColumnLayout { spacing: 9
            Label { text: "Format GLMoney: 7 pól rozdzielonych średnikami. Każdy wiersz możesz osobno przypisać do kontrahenta, centrum kosztów i podkategorii albo wyłączyć z importu."; color: muted; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            TextField { id: importPath; Layout.fillWidth: true; readOnly: true }
            ComboBox { id: importAccount; Layout.fillWidth: true; model: root.accountRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz konto" : currentText }
            Label { text: "Każdy wiersz zawiera datę, kwotę, opis, kontrahenta, centrum kosztów i podkategorię. Importuj zaznaczone:"; color: muted; font.bold: true; Layout.fillWidth: true }
            ListView {
                id: importList
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 5
                model: importRows
                delegate: Rectangle {
                    width: ListView.view.width
                    height: 146
                    radius: 6
                    color: index % 2 ? "#f2f6f2" : "white"
                    border.color: "#d8e2d9"
                    ColumnLayout { anchors.fill: parent; anchors.margins: 7; spacing: 4
                        RowLayout { Layout.fillWidth: true
                            Label { text: date + "  ·  " + Number(amount).toFixed(2).replace(".", ",") + " zł"; font.bold: true; Layout.preferredWidth: 220 }
                            Label { text: description; elide: Text.ElideRight; Layout.fillWidth: true }
                        }
                        RowLayout { Layout.fillWidth: true; spacing: 6
                            ComboBox { Layout.fillWidth: true; model: root.payeeRows; textRole: "name"; valueRole: "id"; currentIndex: root.dictionaryIndex(root.payeeRows, payeeId)
                                onActivated: { importRows.setProperty(index, "payeeId", currentValue); for (var p=0; p<root.payeeRows.length; ++p) if (Number(root.payeeRows[p].id)===Number(currentValue)) { if (Number(root.payeeRows[p].subcategoryId)>0) importRows.setProperty(index,"subcategoryId",Number(root.payeeRows[p].subcategoryId)); break } }
                            }
                            ComboBox { Layout.fillWidth: true; model: root.memberRows; textRole: "name"; valueRole: "id"; currentIndex: root.dictionaryIndex(root.memberRows, memberId); onActivated: importRows.setProperty(index,"memberId",currentValue) }
                            ComboBox { Layout.fillWidth: true; model: root.importSubcategoryRows; textRole: "name"; valueRole: "id"; currentIndex: root.dictionaryIndex(root.importSubcategoryRows, subcategoryId); onActivated: importRows.setProperty(index,"subcategoryId",currentValue) }
                            CheckBox { text: "Importuj"; checked: include; onToggled: importRows.setProperty(index,"include",checked) }
                        }
                        TextField { Layout.fillWidth: true; text: note; placeholderText: "Notatka do transakcji (opcjonalnie)"; onTextEdited: importRows.setProperty(index,"note",text) }
                    }
                }
            }
            Label { id: importError; text: ""; visible: text.length>0; color: "#b54545"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: importDialog.close() }
                Button { text: "Importuj zaznaczone"; highlighted: true; onClicked: { importError.text=financeStore.importCsvRows(importAccount.currentValue,root.importRowsData()); if (importError.text.startsWith("Zaimportowano")) { importDialog.close(); root.reload(); csvMessage.text=importError.text; csvMessageDialog.open() } } }
            }
        }
    }

    ListModel { id: importRows }

    Dialog {
        id: transferDialog
        title: "Transfer między kontami"
        modal: true
        anchors.centerIn: parent
        width: 540
        standardButtons: Dialog.NoButton
        property var sourceSubs: []
        property var targetSubs: []
        contentItem: ColumnLayout { spacing: 9
            Label { text: "Zapisuje wypływ i wpływ jako jedną atomową operację."; color: muted; font.pixelSize: 11 }
            RowLayout { Layout.fillWidth: true
                ComboBox { id: transferSourceAccount; Layout.fillWidth: true; model: root.accountRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Konto źródłowe" : currentText }
                ComboBox { id: transferTargetAccount; Layout.fillWidth: true; model: root.accountRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Konto docelowe" : currentText }
            }
            RowLayout { Layout.fillWidth: true
                ComboBox { id: transferSourcePayee; Layout.fillWidth: true; model: root.payeeRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Płatnik lustrzany źródła" : currentText }
                ComboBox { id: transferTargetPayee; Layout.fillWidth: true; model: root.payeeRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Płatnik lustrzany celu" : currentText }
            }
            RowLayout { Layout.fillWidth: true
                ComboBox { id: transferSourceCategory; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Kategoria wpływu" : currentText; onActivated: transferDialog.sourceSubs=financeStore.dictionary("subcategories",currentValue) }
                ComboBox { id: transferTargetCategory; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Kategoria kosztu" : currentText; onActivated: transferDialog.targetSubs=financeStore.dictionary("subcategories",currentValue) }
            }
            RowLayout { Layout.fillWidth: true
                ComboBox { id: transferSourceSubcategory; Layout.fillWidth: true; model: transferDialog.sourceSubs; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Podkategoria wpływu" : currentText }
                ComboBox { id: transferTargetSubcategory; Layout.fillWidth: true; model: transferDialog.targetSubs; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Podkategoria kosztu" : currentText }
            }
            RowLayout { Layout.fillWidth: true
                ComboBox { id: transferMember; Layout.fillWidth: true; model: root.memberRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Centrum kosztów" : currentText }
                TextField { id: transferAmount; Layout.fillWidth: true; placeholderText: "Kwota"; inputMethodHints: Qt.ImhFormattedNumbersOnly }
                TextField { id: transferDate; Layout.fillWidth: true; text: root.today(); placeholderText: "RRRR-MM-DD" }
            }
            Label { id: transferError; text: ""; visible: text.length>0; color: "#b54545"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: transferDialog.close() }
                Button { text: "Zapisz transfer"; highlighted: true; onClicked: { transferError.text=financeStore.transfer(transferSourceAccount.currentValue,transferSourcePayee.currentValue,transferSourceSubcategory.currentValue,transferTargetAccount.currentValue,transferTargetPayee.currentValue,transferTargetSubcategory.currentValue,transferMember.currentValue,transferDate.text,Number(transferAmount.text.replace(",","."))); if (!transferError.text) { root.reload(); transferDialog.close() } } }
            }
        }
    }

    Dialog {
        id: transactionDialog
        title: "Nowa transakcja"
        modal: true
        anchors.centerIn: parent
        width: 520
        standardButtons: Dialog.NoButton
        contentItem: ColumnLayout { spacing: 10
            Label { text: "Zapis trafi bezpośrednio do bazy GLMoney."; color: muted; font.pixelSize: 11 }
            RowLayout { Layout.fillWidth: true
                TextField { id: transactionDate; text: root.today(); placeholderText: "Data RRRR-MM-DD"; Layout.fillWidth: true }
                TextField { id: transactionAmount; placeholderText: "Kwota"; Layout.fillWidth: true; inputMethodHints: Qt.ImhFormattedNumbersOnly }
            }
            ComboBox { id: transactionAccount; Layout.fillWidth: true; model: root.accountRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz konto" : currentText }
            TextField {
                id: transactionPayeeSearch
                Layout.fillWidth: true
                placeholderText: "Wpisz początek nazwy kontrahenta"
                onTextEdited: {
                    root.transactionPayeeId = 0
                    root.searchTransactionPayees(text)
                    if (root.transactionPayeeMatches.length) transactionPayeeSuggestions.open()
                    else transactionPayeeSuggestions.close()
                }
                onAccepted: {
                    var exact = null
                    for (var i = 0; i < root.payeeRows.length; ++i)
                        if (String(root.payeeRows[i].name).toLocaleLowerCase() === text.trim().toLocaleLowerCase()) { exact = root.payeeRows[i]; break }
                    if (exact) root.chooseTransactionPayee(exact)
                    else if (root.transactionPayeeMatches.length === 1) root.chooseTransactionPayee(root.transactionPayeeMatches[0])
                }
            }
            Popup {
                id: transactionPayeeSuggestions
                parent: transactionPayeeSearch
                x: 0
                y: transactionPayeeSearch.height
                width: transactionPayeeSearch.width
                height: Math.min(260, Math.max(42, root.transactionPayeeMatches.length * 38))
                padding: 2
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                contentItem: ListView {
                    clip: true
                    model: root.transactionPayeeMatches
                    delegate: ItemDelegate {
                        width: ListView.view.width
                        height: 38
                        text: modelData.name
                        onClicked: root.chooseTransactionPayee(modelData)
                    }
                }
            }
            ComboBox { id: transactionCategory; Layout.fillWidth: true; model: root.categoryRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz kategorię" : currentText; onActivated: root.loadSubcategories(currentValue) }
            ComboBox { id: transactionSubcategory; Layout.fillWidth: true; model: root.subcategoryRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz podkategorię" : currentText }
            ComboBox { id: transactionMember; Layout.fillWidth: true; model: root.memberRows; textRole: "name"; valueRole: "id"; displayText: currentIndex<0 ? "Wybierz centrum kosztów" : currentText }
            TextArea { id: transactionNote; Layout.fillWidth: true; Layout.preferredHeight: 70; placeholderText: "Notatka (opcjonalnie)"; wrapMode: TextArea.Wrap }
            CheckBox { id: incomeSwitch; text: "To jest przychód" }
            Label { id: transactionError; text: ""; visible: text.length>0; color: "#b54545"; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            RowLayout { Layout.fillWidth: true; Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: transactionDialog.close() }
                Button { text: "Zapisz transakcję"; highlighted: true; onClicked: { var amount=Number(transactionAmount.text.replace(",",".")); transactionError.text=root.transactionPayeeId ? financeStore.addTransaction(transactionDate.text,root.transactionPayeeId,amount,transactionSubcategory.currentValue,transactionMember.currentValue,transactionAccount.currentValue,transactionNote.text,incomeSwitch.checked) : "Wybierz kontrahenta z podpowiedzi."; if (!transactionError.text) { root.reload(); transactionDialog.close() } } } }
        }
        onOpened: {
            root.transactionPayeeId = 0
            transactionPayeeSearch.clear()
            root.searchTransactionPayees("")
            transactionError.text = ""
        }
    }
}
