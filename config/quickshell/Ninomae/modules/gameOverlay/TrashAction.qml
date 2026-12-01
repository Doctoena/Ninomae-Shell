import qs.modules.common
import qs.services
import qs.modules.common.widgets
import qs.modules.common.functions

// A capture's Trash in its strip: red, and lit while it waits for the second click (armed)
StripAction {
    property bool armed: false
    property string hint: Translation.tr("Move to the Trash")
    implicitWidth: 50
    last: true
    lit: armed
    colour: Appearance.colors.colError
    ink: ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colInk, armed ? 0.4 : 0.8)
    symbol: armed ? "delete_forever" : "delete"
    tip: armed ? Translation.tr("Click again to move to the Trash") : hint
}
