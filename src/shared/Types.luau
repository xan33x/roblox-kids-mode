--!strict
-- Общие типы. Всё, что передаётся между клиентом и сервером (данные remotes,
-- схема профиля игрока), описываем здесь, чтобы обе стороны совпадали.

export type PlayerProfile = {
	version: number,
	coins: number,
}

return nil
