-- Bottom message strip for tutorial steps and hints: a white plate with a
-- 2px rule, Mini Sans text wrapped over up to three lines.

local pd <const> = playdate
local gfx <const> = pd.graphics

class("MessageBar").extends()

local HEIGHT <const> = Constants.MESSAGE_H

function MessageBar:init()
    self.mini = gfx.font.new("fonts/Mini Sans")
    self.text = nil
    self.prompt = nil
end

function MessageBar:show(text, prompt)
    self.text = text
    self.prompt = prompt
end

function MessageBar:clear()
    self.text = nil
end

function MessageBar:draw(top)
    if not self.text then
        return
    end
    local y = top and 0 or 240 - HEIGHT
    gfx.setColor(gfx.kColorWhite)
    gfx.fillRect(0, y, 400, HEIGHT)
    gfx.setColor(gfx.kColorBlack)
    gfx.fillRect(0, top and HEIGHT - 2 or y, 400, 2)
    gfx.setFont(self.mini)
    gfx.drawTextInRect(self.text, 8, y + 8, 384, HEIGHT - 12)
    if self.prompt then
        gfx.drawTextAligned(self.prompt, 392, y + HEIGHT - 13, kTextAlignment.right)
    end
end
