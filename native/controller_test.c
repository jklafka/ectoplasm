// The same button permutation is used on SDL and iPhone.
#include "controller.h"
#include <assert.h>

int main(void) {
    assert(cartridgeSystem("demo.GBA") == Advance);
    assert(cartridgeSystem("game.gbc") == GameBoy);
    assert(cartridgeSystem("test.Nes") == Nintendo);
    assert(cartridgeSystem("cart.smc") == SuperNintendo);
    assert(cartridgeSystem("game.CCI") == Nintendo3DS && cartridgeSystem("game.3ds") == Nintendo3DS);
    assert(cartridgeSystem("game.sfc.blood.state0") < 0);
    Layout profiles[SystemCount];
    for (int i = 0; i < SystemCount; ++i) profiles[i] = standardLayout;
    assignButton(&profiles[Advance], 0, 1);
    Layout saved = readLayout(&profiles[Advance], sizeof(Layout));
    assert(saved.input[0] == 1 && saved.input[1] == 0);
    assert(profiles[Nintendo].input[0] == 0);
    assignButton(&saved, 6, 1);
    assert(saved.input[6] == 1 && saved.input[0] == 6);
    assert(readLayout(&saved, 1).input[0] == 0);
    saved.input[2] = 1;
    assert(readLayout(&saved, sizeof saved).input[0] == 0);
    return 0;
}
