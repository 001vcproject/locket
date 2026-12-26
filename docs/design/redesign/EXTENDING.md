# Adding things without redesigning

Use only existing tokens and templates: `head`, `list`, `row`, `field`, `btn`, `chips`, `seg`, `banner`, `empty`, `skeleton`, `errorState`, sheet, `confirmSheet`, `toast`. In Flutter keep the same registries as plain Dart lists.

## A module
1. Add to `MODULES` (`shell.js`): `{id:'subs', title:'اشتراک‌ها', icon:'repeat', pin:false}`.
2. Add `SCREENS.subs = {tabbed:true, fab:[...], render:()=>`<div class="scroll">${head('اشتراک‌ها',{back:false})}${loadable(list(...))}</div>`}`.
3. Done: More lists it. Only the first three pinned modules are on the bar (Home + 3 + More = 5, never more).

## A setting
Add one row to a group in `settingGroups()` (`s_entry.js`), e.g. `toggle('عنوان','توضیح','key',false)`. A new group is one object `{id,title,icon,rows}`.

## A Home card
Add `{id, render}` to `HOME_CARDS` (`s_home.js`). Order in the list is order on screen. More than 6 cards: the rest sit behind «کارت‌های بیشتر».

## An attention item, an item type, an action
Attention: push `{icon,tone,title,text,cta,go}` in `attention()`. Vault type: add to `TK` and a branch in the editor. Action: add a function to `ACT` and a row in the relevant sheet.

## Overflow rules
| Case | Rule | In prototype |
|---|---|---|
| 4th+ module | listed in More under «همه‌ی بخش‌ها» | yes |
| 12+ modules | add a search field to that list | rule only |
| Home cards > 6 | «کارت‌های بیشتر» | yes |
| Filters > 6 | 5 chips + «همه‌ی فیلترها» sheet | yes (gallery) |
| Settings | groups, one page each; search above 20 rows in a group | search: rule only |
| Many bank accounts | stack keeps 56px peeks and the page scrolls | yes (4) |
| Long Persian labels | tab: first word only, one line; row title: one line ellipsis; sheet/card titles wrap | yes |

The demo button «نمونه‌ی رشد آینده» in the panel adds a sample module, setting and Home card (off by default).

## Build the prototype
`python3 build.py ../../app/assets/fonts index.html` from `prototype/redesign/`.
