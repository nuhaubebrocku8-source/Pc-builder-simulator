# PC Builder Simulator (Godot 4 + GDScript)

Исправленная и максимально проработанная версия проекта для **Godot 4.2+** на Android и ПК.

## Что исправлено
1. Убран `hint_screen_texture` из CRT-шейдера (часто вызывал зависание/чёрный экран на мобильных GPU).
2. `AudioManager` переведён с `AudioStreamGenerator` на `AudioStreamWAV` — стабильный звук на Android без блокировок.
3. Переход в 3D-комнату выполняется через `call_deferred("change_scene_to_file", ...)`, добавлен `WorldEnvironment`, процедурная генерация всех 3 типов комнат, лестница, полки, мусорка с анимацией крышки, кондиционер, свет, Blueprint и физические коробки.
