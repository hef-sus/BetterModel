package kr.toxicity.model.manager.playermodel

import kr.toxicity.model.api.player.PlayerLimb

/**
 * Skin limbs drawn as player heads, textured straight from the player's skin.
 * Each part is moved down by 1024 blocks per part number; core/entity.vsh reads the
 * number back from that height. The numbers must match the tables in skin_entity.vsh.
 */
internal object SkinHeads {

    private const val PART_HEIGHT = 1024F

    /** Set while the built pack contains the shader and item models. */
    @Volatile
    var active = false

    private data class Limb(val part: Int, val name: String, val width: Int, val height: Int, val depth: Int, val bottom: Int)

    private val head = Limb(16, "head", 8, 8, 8, 8)
    private val torso = listOf(
        Limb(1, "chest", 8, 4, 4, 8),
        Limb(2, "waist", 8, 4, 4, 8),
        Limb(3, "hip", 8, 4, 4, 8)
    )
    private val classic = listOf(
        limb(4, "right_arm"), limb(5, "right_forearm"), limb(6, "left_arm"), limb(7, "left_forearm"),
        limb(8, "right_leg"), limb(9, "right_foreleg"), limb(10, "left_leg"), limb(11, "left_foreleg")
    )
    private val slim = listOf(
        limb(12, "right_slim_arm", 3), limb(13, "right_slim_forearm", 3),
        limb(14, "left_slim_arm", 3), limb(15, "left_slim_forearm", 3)
    )

    private fun limb(part: Int, name: String, width: Int = 4) = Limb(part, name, width, 6, 4, 2)

    private fun find(limb: PlayerLimb, isSlim: Boolean): Limb? {
        val name = limb.name.lowercase()
        if (limb == PlayerLimb.HEAD) return head
        torso.firstOrNull { it.name == name }?.let { return it }
        if (isSlim) slim.firstOrNull { it.name.replace("slim_", "") == name }?.let { return it }
        return classic.firstOrNull { it.name == name }
    }

    /** With [isDefault], the item draws the fallback skin from the pack instead of a player's profile. */
    fun model(namespace: String, limb: PlayerLimb, isSlim: Boolean, isDefault: Boolean): String? = find(limb, isSlim)?.let {
        "$namespace:${if (isDefault) "skin_limb_default" else "skin_limb"}/${it.name}"
    }

    fun fallbackTexturePath(namespace: String): String = "assets/$namespace/textures/entity/skin_limb/fallback.png"

    fun shift(limb: PlayerLimb, isSlim: Boolean): Float = -PART_HEIGHT * (find(limb, isSlim)?.part ?: 0)

    /** Item definitions and the shared base model, as pack path to JSON. */
    fun resources(namespace: String): Map<String, String> = buildMap {
        put("assets/$namespace/models/skin_limb/base.json", """{"textures":{"particle":"minecraft:block/soul_sand"}}""")
        (listOf(head) + torso + classic + slim).forEach {
            // The skull model hangs below its origin, so it is turned upright around Z to keep its front facing north
            val transformation = """"transformation":{"translation":[0.5,${it.bottom / 16F},0.5],"left_rotation":[0,0,1,0],""" +
                """"scale":[${it.width / 8F},${it.height / 8F},${it.depth / 8F}],"right_rotation":[0,0,0,1]}"""
            fun item(renderer: String) = """{"model":{"type":"minecraft:special","base":"$namespace:skin_limb/base","model":$renderer,$transformation}}"""
            put("assets/$namespace/items/skin_limb/${it.name}.json", item("""{"type":"minecraft:player_head"}"""))
            put(
                "assets/$namespace/items/skin_limb_default/${it.name}.json",
                item("""{"type":"minecraft:head","kind":"player","texture":"$namespace:skin_limb/fallback"}""")
            )
        }
    }
}
