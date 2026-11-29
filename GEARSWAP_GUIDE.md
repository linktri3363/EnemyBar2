# EB2 + GearSwap: Easy Setup Guide

This guide shows you how to let EnemyBar2 (EB2) help GearSwap pick better gear for your weapon skills.

You do not need to know how to code. Just follow the steps in order.

---

## What does this do?

EB2 watches your hits on a monster. It can tell when your hits are **capped**.

"Capped" means your hits are as strong as they can get. More Attack will not help.
But gear with **PDL** (Physical Damage Limit) can still make them stronger.

When your hits are **fully** capped, GearSwap will put on your **PDL gear** for your weapon skill.
When they are not capped, GearSwap uses your normal weapon skill gear. Nothing changes.

---

## What you need

- **EnemyBar2** installed and working.
- **GearSwap** installed and working.
- At least one job lua that you use with GearSwap.
- Some gear with **PDL** on it. (PDL is short for "Physical Damage Limit +".)

---

## Step 1: Copy the helper file into GearSwap

1. Log in to the game.
2. Type this in the chat box and press Enter:

   ```
   //eb gs install
   ```

3. You should see: **"installed EB2-GearSwap.lua into GearSwap\libs."**

   If it says it is **"already installed and up to date"**, that is fine too.

---

## Step 2: Add one line to your GearSwap lua

You only add this line **one time**.

1. Open your GearSwap `data` folder. It is usually here:

   `C:\Program Files (x86)\Windower\addons\GearSwap\data\`

2. Pick **one** of these files to open. Use the first one that you have:

   - **Your globals file.** Its name looks like `YourName-Globals.lua` or `user-globals.lua`.
     Putting the line here makes it work for **all** of your jobs.
   - **Your job file.** Its name looks like `YourName_WAR.lua` or `WAR.lua`.
     Putting the line here makes it work for **that job only**.

3. Open the file with Notepad.
4. Go to the very **bottom** of the file.
5. Add this line on its own new line:

   ```lua
   include('EB2-GearSwap.lua')
   ```

6. Save the file.

> **Tip:** Copy and paste the line. Typos will stop it from working.

---

## Step 3: Make your PDL gear set

Now tell GearSwap which pieces are your PDL gear.

1. Open your **job file** in Notepad (for example `YourName_WAR.lua`).
2. Find the place where your other `sets.` lines are.
3. Add a set named `sets.PDL`. Put in **only** the pieces you want to swap in.

   Here is an example. Use your own gear names:

   ```lua
   sets.PDL = {
       body = "Sakpata's Breastplate",
       ring1 = "Ephramad's Ring",
   }
   ```

4. **Optional:** You can make a PDL set for just one weapon skill.
   Put the weapon skill's name in brackets, like this:

   ```lua
   sets.PDL['Savage Blade'] = {
       head = "Sakpata's Helm",
   }
   ```

   For Savage Blade, GearSwap will use **both** sets. The Savage Blade pieces win if two pieces use the same slot.

5. **Optional:** Some weapon skills are **magic** (like Aeolian Edge). PDL does not help them.
   To tell GearSwap to **never** swap for one, set it to `false`:

   ```lua
   sets.PDL['Aeolian Edge'] = false
   ```

6. Save the file.

> **Good to know:** `sets.PDL` only **adds** pieces on top of your normal weapon skill set.
> Any slot you leave out stays the same as your normal set.

---

## Step 4: Reload GearSwap and check it

1. Type this and press Enter:

   ```
   //gs reload
   ```

2. Now type this and press Enter:

   ```
   //gs c eb2 status
   ```

3. You should see three lines like these:

   - `v1  framework: Sel` (it might say `Mote` or `none` instead. All of these are fine.)
   - `pDIF: waiting for EB2 ...`
   - `sets.PDL: found`

If it says **`sets.PDL: missing`**, go back to Step 3.

---

## Step 5: Turn on auto-swap in EB2

Auto-swap is **off** until you turn it on. Type this and press Enter:

```
//eb pdif autoswap on
```

You should see: **"GearSwap auto-swap ON."**

EB2 remembers this, even after you log out.

---

## Step 6: Try it out

1. Fight a monster with your melee weapon.
2. Watch the **pDIF** line from EB2. It counts your hits. After about 30 hits it will say one of these:
   - **FULLY CAPPED**: your weapon skills will use your PDL gear.
   - **Partly capped**, **At the cap edge** or **Not capped**: your weapon skills will use your normal gear.
3. Type `//gs c eb2 status` again. It will tell you if it is swapping right now.

> **Tip:** If you want to see the gear change, type `//gs showswaps` and use a weapon skill.

---

## How to turn it off

- **For now** (until GearSwap reloads):
  ```
  //gs c eb2 pdif off
  ```
- **For good:**
  ```
  //eb pdif autoswap off
  ```
- **To remove it completely:** delete the `include('EB2-GearSwap.lua')` line you added in Step 2. Then type `//gs reload`.

---

## Problems and fixes

| What you see | What to do |
|---|---|
| `//eb gs install` says GearSwap's libs folder was not found | Make sure GearSwap is installed in `Windower\addons\GearSwap\`. |
| An error about `EB2-GearSwap.lua` when GearSwap loads | Do Step 1 again. Then check the line from Step 2 for typos. |
| Status says `waiting for EB2` | Make sure EB2 is loaded. Then do Step 5. |
| Status says `sets.PDL: missing` | Do Step 3, then `//gs reload`. |
| It never swaps | It only swaps for **weapon skills**, and only on the monster EB2 measured. Wait until EB2 says **capped**. |
| My other `//gs c` commands stopped working | They should not. Please tell Linktri which command, and which framework your lua uses. |

---

## For lua writers

`EB2-GearSwap.lua` is a small adapter. It works with **Mote's** framework, **Selindrile's** (Sel) framework,
or a lua with **no** framework. It wraps the global `precast` and `self_command` functions. Your original
functions always run first. It only adds gear on top of the set your lua already picked.

EB2 sends one message to GearSwap, and only when something changes:

```
gs c eb2 pdif 1 <yes|no|unknown> <target id> <verdict>
```

EB2 decides when PDL should be used. The GearSwap file just follows the message. So changes to EB2's math
never need a change to your lua.

Two optional hooks for your own logic:

```lua
-- Change or cancel the PDL pieces in special cases. Return the set, or nil to skip.
function eb2_pdl_filter(spell, set)
    if buffactive['Saber Dance'] and set.legs then
        local s = set_combine(set, {}); s.legs = nil; return s
    end
    return set
end

-- True when EB2 has a verdict for this target. Use it to let your own "PDL in Sortie" style
-- logic step aside when EB2 knows better.
if not (EB2GS and EB2GS.pdif_decided and EB2GS.pdif_decided(spell)) then
    -- your fallback swaps here
end
```
