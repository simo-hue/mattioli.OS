import Foundation

// Keep all five mobile locales together, including the widget's short labels.
enum L {
    static func word(_ en: String, _ it: String, _ es: String, _ de: String, _ ar: String) -> String {
        switch Locale.preferredLanguages.first?.prefix(2) {
        case "it": return it
        case "de": return de
        case "es": return es
        case "ar": return ar
        default: return en
        }
    }
    static let today = word("Today", "Oggi", "Hoy", "Heute", "اليوم")
    static let left = word("Remaining", "Rimaste", "Pendientes", "Offen", "المتبقي")
    static let allDone = word("All done", "Tutto fatto", "Todo listo", "Alles erledigt", "اكتمل الكل")
    static let rest = word("Rest day", "Giorno libero", "Día libre", "Ruhetag", "يوم راحة")
    static let widget = word("See today’s habits at a glance.", "Le abitudini di oggi a colpo d’occhio.", "Tus hábitos de hoy de un vistazo.", "Deine Gewohnheiten für heute im Blick.", "عادات اليوم في لمحة.")
    static let setup = word("On iPhone, open Evolve → Privacy & Security and turn on Apple Watch.", "Su iPhone, apri Evolve → Privacy e sicurezza e attiva Apple Watch.", "En el iPhone, abre Evolve → Privacidad y seguridad y activa Apple Watch.", "Öffne Evolve auf dem iPhone und aktiviere Apple Watch unter Datenschutz und Sicherheit.", "افتح Evolve على iPhone وفعّل Apple Watch في الخصوصية والأمان.")
    static let waiting = word("Waiting for iPhone", "In attesa di iPhone", "Esperando al iPhone", "Warte auf iPhone", "بانتظار iPhone")
    static let changes = word("Pending changes", "Modifiche in attesa", "Cambios pendientes", "Ausstehende Änderungen", "تغييرات معلّقة")
    static let rejected = word("Some edits could not be applied. Check the original items and limits on iPhone.", "Alcune modifiche non applicate. Verifica gli elementi e i limiti su iPhone.", "Algunos cambios no se aplicaron. Revisa los elementos y límites en el iPhone.", "Einige Änderungen fehlen. Prüfe Einträge und Limits auf dem iPhone.", "تعذر تطبيق بعض التغييرات. تحقق من العناصر والحدود على iPhone.")
    static let empty = word("No habits scheduled", "Nessuna abitudine prevista", "Sin hábitos programados", "Keine Gewohnheiten geplant", "لا عادات مجدولة")
    static let done = word("Done", "Fatto", "Hecho", "Erledigt", "تم")
    static let missed = word("Missed", "Mancata", "No realizado", "Verpasst", "لم تتحقق")
    static let clear = word("Clear", "Azzera", "Borrar", "Zurücksetzen", "مسح")
    static let undo = word("Undo", "Annulla", "Deshacer", "Rückgängig", "تراجع")
    static let automatic = word("Automatic", "Automatica", "Automático", "Automatisch", "تلقائي")
    static let override = word("Override for today", "Modifica per oggi", "Cambiar solo hoy", "Heute manuell", "تعديل لليوم")
    static let resume = word("Resume automatic", "Ripristina automatica", "Volver a automático", "Automatik fortsetzen", "استئناف التحقق")
    static let unknown = word("Unverified", "Non verificata", "Sin verificar", "Unbestätigt", "لم يتم التحقق")
    static let manual = word("Manual", "Manuale", "Manual", "Manuell", "يدوي")
    static let more = word("More actions", "Altre azioni", "Más acciones", "Weitere Aktionen", "خيارات أخرى")
    static let goals = word("Goals", "Obiettivi", "Objetivos", "Ziele", "الأهداف")
    static let newGoal = word("New goal", "Nuovo obiettivo", "Nuevo objetivo", "Neues Ziel", "هدف جديد")
    static let title = word("Goal title", "Titolo", "Título", "Titel", "عنوان الهدف")
    static let noGoals = word("No active goals", "Nessun obiettivo attivo", "Sin objetivos activos", "Keine aktiven Ziele", "لا أهداف نشطة")
    static let period = word("Period", "Periodo", "Periodo", "Zeitraum", "الفترة")
    static let category = word("Category", "Categoria", "Categoría", "Kategorie", "الفئة")
    static let none = word("None", "Nessuna", "Ninguna", "Keine", "بدون")
    static let weekly = word("This week", "Questa settimana", "Esta semana", "Diese Woche", "هذا الأسبوع")
    static let monthly = word("This month", "Questo mese", "Este mes", "Dieser Monat", "هذا الشهر")
    static let quarterly = word("This quarter", "Questo trimestre", "Este trimestre", "Dieses Quartal", "هذا الربع")
    static let annual = word("This year", "Quest’anno", "Este año", "Dieses Jahr", "هذا العام")
    static let lifetime = word("Lifetime", "Vita", "Toda la vida", "Lebensziele", "مدى الحياة")
    static let week = word("Week", "Settimana", "Semana", "Woche", "أسبوع")
    static let month = word("Month", "Mese", "Mes", "Monat", "شهر")
    static let quarter = word("Quarter", "Trimestre", "Trimestre", "Quartal", "ربع سنة")
    static let year = word("Year", "Anno", "Año", "Jahr", "سنة")
    static let life = word("Lifetime", "Vita", "Vida", "Leben", "مدى الحياة")
    static let completed = word("Completed", "Completato", "Completado", "Erreicht", "مكتمل")
    static let failed = word("Failed", "Fallito", "Fallido", "Verfehlt", "لم يتحقق")
    static let reopen = word("Reopen", "Riattiva", "Reactivar", "Reaktivieren", "إعادة فتح")
    static let closed = word("Past results", "Conclusi", "Finalizados", "Abgeschlossen", "المنتهية")
    static let limit = word("Goal limit reached", "Limite obiettivi raggiunto", "Límite alcanzado", "Ziellimit erreicht", "بلغت حد الأهداف")
    static let checkin = word("Check-in", "Check-in", "Registro", "Check-in", "تسجيل اليوم")
    static let mood = word("Mood", "Umore", "Ánimo", "Stimmung", "المزاج")
    static let energy = word("Energy", "Energia", "Energía", "Energie", "الطاقة")
    static let next = word("Next", "Avanti", "Siguiente", "Weiter", "التالي")
    static let save = word("Save", "Salva", "Guardar", "Sichern", "حفظ")
    static let saved = word("Saved", "Salvato", "Guardado", "Gespeichert", "تم الحفظ")
    static let update = word("Update", "Aggiorna", "Actualizar", "Ändern", "تحديث")
    static let snooze = word("Later · 10 min", "Tra 10 min", "En 10 min", "In 10 Min.", "بعد ١٠ دقائق")
    static let pending = word("Pending", "In attesa", "Pendiente", "Offen", "قيد الانتظار")
    static let retry = word("Refresh", "Aggiorna", "Actualizar", "Aktualisieren", "تحديث")
    static let error = word("Couldn’t save. Try again.", "Salvataggio non riuscito. Riprova.", "No se guardó. Reinténtalo.", "Speichern fehlgeschlagen. Erneut versuchen.", "تعذر الحفظ. حاول مجددًا.")
}
