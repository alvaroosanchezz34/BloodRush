local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage.Shared.Config
local ConfigValidator = require(Config.ConfigValidator)
local MovementConfig = require(Config.MovementConfig)
local CombatConfig = require(Config.CombatConfig)
local WeaponConfig = require(Config.WeaponConfig)
local EnemyConfig = require(Config.EnemyConfig)
local StyleConfig = require(Config.StyleConfig)
local AudioConfig = require(Config.AudioConfig)
local InputConfig = require(Config.InputConfig)
local TestUtil = require(script.Parent.TestUtil)

local deepCopy = TestUtil.deepCopy
local hasError = TestUtil.hasError

return function()
	describe("ConfigValidator.validateAll", function()
		it("accepts the shipping configuration", function()
			local errors = ConfigValidator.validateAll()
			if #errors > 0 then
				print(table.concat(errors, "\n"))
			end
			expect(#errors).to.equal(0)
		end)
	end)

	describe("movement rules", function()
		it("requires sliding to be faster than running", function()
			local movement = deepCopy(MovementConfig)
			movement.Slide.EntrySpeed = movement.Ground.MaxSpeed - 1
			local errors = {}
			ConfigValidator.validateMovement(movement, errors)
			expect(hasError(errors, "Slide.EntrySpeed must exceed Ground.MaxSpeed")).to.equal(true)
		end)

		it("rejects a field of view beyond the Roblox limit", function()
			local movement = deepCopy(MovementConfig)
			movement.Camera.FieldOfView = 115
			local errors = {}
			ConfigValidator.validateMovement(movement, errors)
			expect(hasError(errors, "SpeedFovBonus must not exceed")).to.equal(true)
		end)

		it("rejects anti-cheat bounds slower than legitimate movement", function()
			local movement = deepCopy(MovementConfig)
			movement.Validation.MaxHorizontalSpeed = movement.Dash.Speed
			local errors = {}
			ConfigValidator.validateMovement(movement, errors)
			expect(hasError(errors, "MaxHorizontalSpeed")).to.equal(true)
		end)
	end)

	describe("combat rules", function()
		it("keeps the parry window inside sane bounds", function()
			local combat = deepCopy(CombatConfig)
			combat.Parry.Window = 1
			local errors = {}
			ConfigValidator.validateCombat(combat, errors)
			expect(hasError(errors, "Combat.Parry.Window")).to.equal(true)
		end)

		it("refuses healing that grows with distance", function()
			local combat = deepCopy(CombatConfig)
			combat.Blood.FarHealFraction = 0.9
			local errors = {}
			ConfigValidator.validateCombat(combat, errors)
			expect(hasError(errors, "must not increase with distance")).to.equal(true)
		end)
	end)

	describe("weapon rules", function()
		it("detects references to unknown sounds", function()
			local weapons = deepCopy(WeaponConfig)
			weapons.Rift6.Audio.Fire = "DoesNotExist"
			local errors = {}
			ConfigValidator.validateWeapons(weapons, AudioConfig, errors)
			expect(hasError(errors, "unknown sound 'DoesNotExist'")).to.equal(true)
		end)

		it("detects duplicated slots", function()
			local weapons = deepCopy(WeaponConfig)
			weapons.Breach12.Slot = 1
			local errors = {}
			ConfigValidator.validateWeapons(weapons, AudioConfig, errors)
			expect(hasError(errors, "is already used by")).to.equal(true)
		end)

		it("requires projectile data for projectile weapons", function()
			local weapons = deepCopy(WeaponConfig)
			weapons.Gravemaker.Projectile = nil
			local errors = {}
			ConfigValidator.validateWeapons(weapons, AudioConfig, errors)
			expect(hasError(errors, "has no Projectile config")).to.equal(true)
		end)
	end)

	describe("enemy rules", function()
		it("rejects parryable attacks that telegraph faster than the parry window", function()
			local enemies = deepCopy(EnemyConfig)
			enemies.Scrapper.Attacks[1].Windup = CombatConfig.Parry.Window / 2
			local errors = {}
			ConfigValidator.validateEnemies(enemies, CombatConfig, AudioConfig, errors)
			expect(hasError(errors, "Windup is shorter than the parry window")).to.equal(true)
		end)

		it("rejects boss phases that reference foreign attacks", function()
			local enemies = deepCopy(EnemyConfig)
			table.insert(enemies.RedWarden.Phases[2].AttackIds, "ScrapperClaw")
			local errors = {}
			ConfigValidator.validateEnemies(enemies, CombatConfig, AudioConfig, errors)
			expect(hasError(errors, "references attack 'ScrapperClaw'")).to.equal(true)
		end)

		it("rejects duplicated attack ids", function()
			local enemies = deepCopy(EnemyConfig)
			enemies.Sentry.Attacks[1].Id = "ScrapperClaw"
			local errors = {}
			ConfigValidator.validateEnemies(enemies, CombatConfig, AudioConfig, errors)
			expect(hasError(errors, "duplicates an attack id")).to.equal(true)
		end)
	end)

	describe("style rules", function()
		it("requires ascending rank thresholds", function()
			local style = deepCopy(StyleConfig)
			style.Ranks[3].Threshold = 10
			local errors = {}
			ConfigValidator.validateStyle(style, errors)
			expect(hasError(errors, "strictly ascending")).to.equal(true)
		end)

		it("requires non-increasing repetition multipliers", function()
			local style = deepCopy(StyleConfig)
			style.Repetition.Multipliers = { 1, 0.5, 0.8 }
			local errors = {}
			ConfigValidator.validateStyle(style, errors)
			expect(hasError(errors, "non-increasing")).to.equal(true)
		end)
	end)

	describe("audio rules", function()
		it("rejects malformed asset ids", function()
			local audio = deepCopy(AudioConfig)
			audio.Sfx.Jump.AssetId = "12345"
			local errors = {}
			ConfigValidator.validateAudio(audio, StyleConfig, errors)
			expect(hasError(errors, "Audio.Sfx.Jump.AssetId")).to.equal(true)
		end)

		it("accepts well-formed asset ids", function()
			local audio = deepCopy(AudioConfig)
			audio.Sfx.Jump.AssetId = "rbxassetid://1234567890"
			local errors = {}
			ConfigValidator.validateAudio(audio, StyleConfig, errors)
			expect(hasError(errors, "Audio.Sfx.Jump.AssetId")).to.equal(false)
		end)

		it("requires all five music states", function()
			local audio = deepCopy(AudioConfig)
			audio.Music.States[4] = nil
			local errors = {}
			ConfigValidator.validateAudio(audio, StyleConfig, errors)
			expect(hasError(errors, "Audio.Music.States[4] is missing")).to.equal(true)
		end)

		it("lists placeholder assets", function()
			local missing = ConfigValidator.listMissingAssets(AudioConfig)
			expect(#missing > 0).to.equal(true)
			expect(table.find(missing, "Sfx.Rift6Fire")).to.be.ok()
		end)
	end)

	describe("input rules", function()
		it("rejects a key bound to two actions", function()
			local input = deepCopy(InputConfig)
			table.insert(input.Actions.Dash.Keys, Enum.KeyCode.Space)
			local errors = {}
			ConfigValidator.validateInput(input, errors)
			expect(hasError(errors, "reuses Space")).to.equal(true)
		end)
	end)
end
