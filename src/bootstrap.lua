-- src/bootstrap.lua — клиентский entry: связывает модули, выполняется последним
-- (ui.lua живёт в menustate-бандле и сюда не входит — иначе бандл падал на старте)
local util = require("util")

local autorp    = require("features/autorp")
local netdumper = require("features/netdumper")
local chatlog   = require("features/chatlog")

autorp.init()
netdumper.init()
chatlog.init()

util.log("ready: fw_rp <arrest|crime>, меню Fableware -> AutoRP / NetDumper / ChatLog")
