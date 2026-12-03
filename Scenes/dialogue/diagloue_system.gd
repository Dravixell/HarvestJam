extends Node2D


@onready var timer: Timer = $Node2D/Timer
@onready var dialogue_text: RichTextLabel = $Node2D/Control/DialogueText
@onready var dialogue_se: AudioStreamPlayer = $Node2D/DialogueSe


var dialogues = [
	"Well, well, well... Another contestant.",
	"Hmm... Not exactly what I was expecting.",
	"ANYWAY! Welcome to the greatest tennis tournament in the world!",
	"At least... that's what the posters say.",
	"Now, pay attention. I won't repeat myself.",
	"Use W, A, S and D to move around.",
	"Press SPACE to swing your racket,while aiming at the target with your mouse.",
	"That's it! Pretty simple, even for you.",
	"Now, here's the interesting part...",
	"The winner gets a HUGE prize!",
	"What's the prize, you ask?",
	"Heh... You'll find out at the end.",
	"Wouldn't want to ruin the surprise, would we?",
	"Now get out there and try not to embarrass yourself!",
	"it won't be easy kid.",
	"GOOD LUCK!"
]

var current_line = 0
var typing = false
var transitioning := false


func _ready():
	show_line()


func show_line():
	if current_line >= dialogues.size():
		end_dialogue()
		return
	
	dialogue_text.text = dialogues[current_line]
	dialogue_text.visible_characters = 0
	
	typing = true
	dialogue_se.play()
	timer.start()


func _on_timer_timeout():
	dialogue_text.visible_characters += 1
	
	if dialogue_text.visible_characters >= dialogue_text.get_total_character_count():
		timer.stop()
		dialogue_se.stop()
		typing = false


func _unhandled_input(event):
	if transitioning:
		return

	if event.is_action_pressed("ui_accept"):
		if typing:
			timer.stop()
			dialogue_se.stop()
			dialogue_text.visible_characters = -1
			typing = false
		else:
			current_line += 1
			show_line()


func end_dialogue():
	if transitioning:
		return

	transitioning = true
	timer.stop()
	dialogue_se.stop()
	SceneTransition.go_to("res://Scenes/Game/boss_1_level.tscn")
	print("Dialogue finished!")
