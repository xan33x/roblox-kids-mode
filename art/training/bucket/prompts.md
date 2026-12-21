# Вёдра тренировки «Вытащи со дна» — промпты для Gemini

Этап «Ведро», 5 грейдов: уровни 0 / 15 / 30 / 50 / 75; с уровня 100 — пруд.
Каждое ведро — отдельная картинка. По ним строим модели в Blender (`art/training/bucket/`).
Сначала вставь в Gemini общий блок стиля, затем промпт нужного ведра.

## Общий блок стиля (вставлять перед каждым промптом)

```
Stylized 3D game asset for a cheerful Roblox fishing game for kids aged 7–14.
Chunky, simple shapes with soft bevelled edges, bright saturated colours, clean hand-painted look,
readable from far away on a phone screen. Single object only, centred, three-quarter view from
slightly above, plain light-grey background, soft studio lighting, gentle shadow under the object.
The bucket is about as wide as it is tall, has an open top with water inside and a curved handle.
No text, no letters, no logos, no characters, no watermark. Original design.
```

## 1. Wooden Bucket — уровень 0

```
A wooden bucket made of warm brown vertical planks held by two dark iron hoops,
a rope handle, slightly uneven plank tops, a few cartoon nail heads, clear blue water inside
with a small splash on the rim. Cosy, humble starter item.
```

## 2. Tin Bucket — уровень 15

```
A grey tin bucket with a ribbed band around the middle, a couple of friendly dents,
a thin wire handle with a red wooden grip, a small fish-shaped sticker on the side (simple
fish silhouette, no text), blue water inside. Looks like a step up from wood but still everyday.
```

## 3. Copper Bucket — уровень 30

```
A polished copper bucket with orange-brown metal, a row of round rivets along the top and bottom,
a hint of green patina at the seams, a thick curved copper handle, a small brass valve tap near the
bottom, bright water inside. Feels sturdy and "level up".
```

## 4. Golden Bucket — уровень 50

```
A shiny gold bucket with an embossed wave pattern around the side, a chunky gold handle with a
small anchor emblem on top, tiny sparkles on the metal, glowing turquoise water inside.
Treasure-like and exciting, clearly rare.
```

## 5. Diamond Bucket — уровень 75

```
A bucket carved from translucent light-blue crystal with faceted diamond surfaces, a silver
handle set with small gems, soft inner glow, glittering water that shines inside, a few floating
sparkles around it. The most magical bucket, top tier before the pond.
```

## Если нужен ракурс для моделирования

Добавь к промпту ведра:

```
Show the same bucket in three views side by side: front, side and top, orthographic,
same scale, same plain background.
```
