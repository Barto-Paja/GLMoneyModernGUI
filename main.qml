import QtQuick 6.2
import QtQuick.Controls 6.2
import QtQuick.Layouts 6.2

Window {
    id: root
    width: 1440
    height: 900
    minimumWidth: 1050
    minimumHeight: 700
    visible: true
    title: "GLMoney · Finanse osobiste"
    color: "#f5f7fb"

    property int page: 0
    property string ink: "#192438"
    property string muted: "#78859a"
    property string accent: "#4169e1"
    property var transactions: [
        {name:"Wynagrodzenie", detail:"Praca · Konto główne", date:"Dzisiaj, 09:14", amount:"+ 8 450,00 zł", income:true, icon:"↗", tint:"#e8f7ef", color:"#209365"},
        {name:"Zakupy spożywcze", detail:"Lidl · Żywność", date:"Dzisiaj, 08:32", amount:"− 186,42 zł", income:false, icon:"⌂", tint:"#fff1e8", color:"#dc8251"},
        {name:"Rachunek za internet", detail:"Orange · Rachunki", date:"Wczoraj", amount:"− 69,99 zł", income:false, icon:"⌁", tint:"#eef0ff", color:"#6975cf"},
        {name:"Kawa i śniadanie", detail:"Green Caffè · Jedzenie", date:"Wczoraj", amount:"− 34,50 zł", income:false, icon:"☕", tint:"#fff6df", color:"#b58a25"}
    ]

    Component.onCompleted: {
        if (financeStore.connected) transactions = financeStore.recentTransactions(8)
    }
    Connections {
        target: financeStore
        function onTransactionsChanged() { root.transactions = financeStore.recentTransactions(8) }
    }

    Rectangle {
        width: 244; height: parent.height; color: "#fff"
        Rectangle { width: 1; height: parent.height; anchors.right: parent.right; color: "#e9edf3" }
        ColumnLayout {
            anchors.fill: parent; anchors.margins: 22; spacing: 0
            RowLayout {
                Layout.fillWidth: true; Layout.bottomMargin: 40; spacing: 11
                Rectangle { width: 38; height: 38; radius: 12; color: "#4169e1"
                    Text { anchors.centerIn: parent; text: "G"; color: "white"; font.pixelSize: 22; font.bold: true }
                }
                Column { spacing: 1
                    Text { text: "GLMoney"; color: ink; font.pixelSize: 18; font.bold: true }
                    Text { text: "TWOJE FINANSE"; color: muted; font.pixelSize: 9; font.letterSpacing: 1.4 }
                }
            }
            Text { text: "MENU GŁÓWNE"; color: "#9aa5b5"; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.2; Layout.bottomMargin: 12 }
            Repeater {
                model: [{label:"Przegląd", symbol:"◫"},{label:"Transakcje", symbol:"⇄"},{label:"Planowanie", symbol:"◎"},{label:"Słowniki", symbol:"▦"}]
                delegate: Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 44; Layout.bottomMargin: 5; radius: 10
                    color: root.page === index ? "#edf2ff" : "transparent"
                    RowLayout { anchors.fill: parent; anchors.leftMargin: 12; spacing: 12
                        Text { text: modelData.symbol; color: root.page === index ? accent : muted; font.pixelSize: 18; Layout.preferredWidth: 20 }
                        Text { text: modelData.label; color: root.page === index ? accent : "#526075"; font.pixelSize: 13; font.weight: root.page === index ? Font.DemiBold : Font.Normal }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.page = index }
                }
            }
            Item { Layout.fillHeight: true }
            Rectangle {
                Layout.fillWidth: true; Layout.preferredHeight: 100; radius: 12; color: "#f5f7fb"; Layout.bottomMargin: 15
                Column { anchors.fill: parent; anchors.margins: 14; spacing: 7
                    Text { text: "Wskazówka"; color: ink; font.pixelSize: 12; font.bold: true }
                    Text { text: "Regularnie zapisuj wydatki, aby lepiej rozumieć swój budżet."; color: muted; font.pixelSize: 11; wrapMode: Text.WordWrap; width: parent.width }
                }
            }
            RowLayout { Layout.fillWidth: true; spacing: 10
                Rectangle { width: 34; height: 34; radius: 17; color: "#e8ecf5"; Text { anchors.centerIn: parent; text: "B"; color: accent; font.bold: true } }
                Column { spacing: 2; Text { text: "Mój profil"; color: ink; font.pixelSize: 12; font.bold: true }
                    Text { text: "Użytkownik"; color: muted; font.pixelSize: 10 } }
            }
        }
    }

    Dialog {
        id: transactionDialog
        title: "Nowa transakcja"
        modal: true
        anchors.centerIn: parent
        width: 430
        standardButtons: Dialog.NoButton
        background: Rectangle { radius: 16; color: "white"; border.color: "#e8ecf3" }
        contentItem: ColumnLayout {
            spacing: 13
            Label { text: "Uzupełnij szczegóły operacji"; color: muted; font.pixelSize: 12 }
            Label { text: "Opis"; color: ink; font.pixelSize: 11; font.bold: true }
            TextField { id: transactionName; Layout.fillWidth: true; placeholderText: "np. Zakupy spożywcze" }
            Label { text: "Kwota (zł)"; color: ink; font.pixelSize: 11; font.bold: true }
            TextField { id: transactionAmount; Layout.fillWidth: true; placeholderText: "0,00"; inputMethodHints: Qt.ImhFormattedNumbersOnly }
            Label { id: transactionError; text: ""; color: "#c74a4a"; font.pixelSize: 11; visible: text.length > 0; wrapMode: Text.WordWrap; Layout.fillWidth: true }
            Label { text: "Rodzaj"; color: ink; font.pixelSize: 11; font.bold: true }
            ComboBox { id: transactionType; Layout.fillWidth: true; model: ["Wydatek", "Przychód"] }
            RowLayout { Layout.fillWidth: true; Layout.topMargin: 8
                Item { Layout.fillWidth: true }
                Button { text: "Anuluj"; onClicked: transactionDialog.close() }
                Button {
                    text: "Zapisz transakcję"
                    onClicked: {
                        var amount = Number(transactionAmount.text.replace(",", "."))
                        if (transactionName.text.trim().length === 0 || !isFinite(amount) || amount <= 0) return
                        var income = transactionType.currentIndex === 1
                        if (financeStore.connected) {
                            var error = financeStore.addTransaction(transactionName.text.trim(), amount, income)
                            if (error.length > 0) { transactionError.text = error; return }
                            transactionError.text = ""
                            transactionDialog.close()
                            return
                        }
                        var next = root.transactions.slice()
                        next.unshift({name: transactionName.text.trim(), detail: income ? "Przychód · Konto główne" : "Wydatek · Konto główne", date: "Teraz", amount: (income ? "+ " : "− ") + amount.toFixed(2).replace(".", ",") + " zł", income: income, icon: income ? "↗" : "−", tint: income ? "#e8f7ef" : "#fff1e8", color: income ? "#209365" : "#dc8251"})
                        root.transactions = next
                        transactionName.clear()
                        transactionAmount.clear()
                        transactionDialog.close()
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.left: parent.left; anchors.leftMargin: 244; anchors.right: parent.right
        anchors.top: parent.top; anchors.bottom: parent.bottom; anchors.margins: 34; spacing: 22
        RowLayout {
            Layout.fillWidth: true
            Column { spacing: 5
                Text { text: ["Dzień dobry! 👋", "Transakcje", "Planowanie", "Słowniki"][root.page]; color: ink; font.pixelSize: 26; font.bold: true }
                Text { text: ["Oto podsumowanie Twoich finansów.", "Przeglądaj i zapisuj operacje na swoich kontach.", "Miej swoje cele finansowe pod kontrolą.", "Zarządzaj kategoriami i pozostałymi danymi."][root.page]; color: muted; font.pixelSize: 13 }
            }
            Item { Layout.fillWidth: true }
            Button {
                text: "+  Dodaj transakcję"; Layout.preferredHeight: 42
                background: Rectangle { radius: 9; color: accent }
                contentItem: Text { text: parent.text; color: "white"; font.pixelSize: 12; font.bold: true; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; leftPadding: 16; rightPadding: 16 }
                onClicked: transactionDialog.open()
            }
        }
        RowLayout {
            Layout.fillWidth: true; spacing: 15
            Repeater {
                model: [
                    {title:"SALDO ŁĄCZNIE", value:"24 680,50 zł", note:"Na wszystkich kontach", icon:"◉", color:"#4169e1", trend:"+ 4,8%"},
                    {title:"PRZYCHODY · GRUDZIEŃ", value:"12 450,00 zł", note:"w tym miesiącu", icon:"↗", color:"#23946a", trend:"+ 8,2%"},
                    {title:"WYDATKI · GRUDZIEŃ", value:"4 328,75 zł", note:"w tym miesiącu", icon:"↘", color:"#e27b58", trend:"− 2,1%"}
                ]
                delegate: Rectangle {
                    Layout.fillWidth: true; Layout.preferredHeight: 142; radius: 13; color: "white"; border.color: "#edf0f5"
                    ColumnLayout { anchors.fill: parent; anchors.margins: 18; spacing: 8
                        RowLayout { Layout.fillWidth: true
                            Text { text: modelData.title; color: muted; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1; Layout.fillWidth: true }
                            Rectangle { width: 30; height: 30; radius: 9; color: modelData.color+"15"; Text { anchors.centerIn: parent; text: modelData.icon; color: modelData.color; font.pixelSize: 16 } }
                        }
                        Text { text: modelData.value; color: ink; font.pixelSize: 23; font.bold: true }
                        RowLayout { Layout.fillWidth: true
                            Text { text: modelData.note; color: muted; font.pixelSize: 10; Layout.fillWidth: true }
                            Text { text: modelData.trend; color: modelData.color; font.pixelSize: 10; font.bold: true }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true; Layout.fillHeight: true; spacing: 16
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 2; radius: 13; color: "white"; border.color: "#edf0f5"
                ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 14
                    RowLayout { Layout.fillWidth: true
                        Column { spacing: 3; Text { text: "Ostatnie transakcje"; color: ink; font.pixelSize: 15; font.bold: true }
                    Text { text: "Najnowsze operacje na Twoich kontach"; color: muted; font.pixelSize: 10 } }
                        Item { Layout.fillWidth: true }
                        Button { text: "Wszystkie →"; flat: true; onClicked: root.page = 1 }
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: "#edf0f5" }
                    Repeater {
                        model: root.transactions
                        delegate: RowLayout {
                            Layout.fillWidth: true; Layout.preferredHeight: 53; spacing: 11
                            Rectangle { width: 36; height: 36; radius: 11; color: modelData.tint; Text { anchors.centerIn: parent; text: modelData.icon; color: modelData.color; font.pixelSize: 17 } }
                            Column { spacing: 3; Layout.fillWidth: true
                                Text { text: modelData.name; color: ink; font.pixelSize: 12; font.bold: true }
                                Text { text: modelData.detail; color: muted; font.pixelSize: 10 }
                            }
                            Text { text: modelData.date; color: muted; font.pixelSize: 10; Layout.preferredWidth: 92 }
                            Text { text: modelData.amount; color: modelData.income ? "#209365" : ink; font.pixelSize: 12; font.bold: true; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 110 }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
            Rectangle {
                Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 1; Layout.minimumWidth: 220; radius: 13; color: "white"; border.color: "#edf0f5"
                ColumnLayout { anchors.fill: parent; anchors.margins: 20; spacing: 15
                    Text { text: "Wydatki według kategorii"; color: ink; font.pixelSize: 14; font.bold: true }
                    Text { text: "GRUDZIEŃ 2026"; color: muted; font.pixelSize: 9; font.bold: true; font.letterSpacing: 1 }
                    RowLayout { Layout.fillWidth: true; Layout.topMargin: 7
                        Rectangle { width: 48; height: 48; radius: 24; color: "#eff2ff"; Text { anchors.centerIn: parent; text: "⌂"; color: accent; font.pixelSize: 21 } }
                        Column { spacing: 3; Layout.fillWidth: true; Text { text: "Dom i rachunki"; color: ink; font.pixelSize: 11; font.bold: true }
                    Text { text: "Największa kategoria"; color: muted; font.pixelSize: 9 } }
                    }
                    Repeater {
                        model: [{name:"Dom i rachunki", amount:"1 620 zł", pct:0.72, color:"#4169e1"},{name:"Żywność", amount:"1 240 zł", pct:0.55, color:"#38a889"},{name:"Transport", amount:"780 zł", pct:0.34, color:"#efa85c"},{name:"Pozostałe", amount:"688 zł", pct:0.3, color:"#a48bd8"}]
                        delegate: ColumnLayout { Layout.fillWidth: true; spacing: 6
                            RowLayout { Layout.fillWidth: true; Text { text: modelData.name; color: "#566277"; font.pixelSize: 10; Layout.fillWidth: true }
                    Text { text: modelData.amount; color: ink; font.pixelSize: 10; font.bold: true } }
                            Rectangle { Layout.fillWidth: true; height: 5; radius: 3; color: "#f0f2f6"
                                Rectangle { width: parent.width * modelData.pct; height: parent.height; radius: 3; color: modelData.color }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    Text { text: financeStore.status; color: "#9aa5b5"; font.pixelSize: 9; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                }
            }
        }
    }
}
