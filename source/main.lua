import "CoreLibs/object"
import "CoreLibs/graphics"
import "CoreLibs/timer"
import "CoreLibs/ui"

import "constants"
import "puzzles"
import "model/combinations"
import "model/board"
import "model/solver"
import "game_input"
import "best_times"
import "teaching/content"
import "teaching/lessons"
import "teaching/mastery"
import "teaching/tutorial"
import "teaching/hints"
import "ui/feel"
import "ui/board"
import "ui/book"
import "ui/menus"
import "ui/pack"
import "ui/message"
import "crankuro"

local pd <const> = playdate

local game = CranKuro()

function pd.gameWillPause()
    game:gameWillPause()
end

function pd.gameWillResume()
    game:gameWillResume()
end
pd.deviceDidUnlock = pd.gameWillResume   -- unlocking does not go through resume

function pd.gameWillTerminate()
    game:keepBoard()
end
pd.deviceWillSleep = pd.gameWillTerminate

function pd.update()
    game:update()
    pd.timer.updateTimers()
end
