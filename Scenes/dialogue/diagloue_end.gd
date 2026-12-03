extends Node2D


@onready var dialogue_text: RichTextLabel = $Node2D/Control/DialogueText
@onready var character_name: Label = $Node2D/Control/CharacterName
@onready var timer: Timer = $Node2D/Timer
@onready var dialogue_se: AudioStreamPlayer = $Node2D/DialogueSe


var dialogues = [
	{"name": "OLD MAN", "text": "WELL, WELL, WELL! LOOK WHO MADE IT!"},
	{"name": "OLD MAN", "text": "CONGRATULATIONS! YOU ARE THE CHAMPION!"},
	{"name": "OLD MAN", "text": "And now... it's time for your grand prize."},
	{"name": "PLAYER", "text": "Finally! I've been waiting for this!"},
	{"name": "OLD MAN", "text": "ARE YOU READY?!"},
	{"name": "PLAYER", "text": "YES!"},
	{"name": "OLD MAN", "text": "YOUR GRAND PRIZE IS..."},
	{"name": "OLD MAN", "text": "ONE... SINGLE... TENNIS BALL!"},
	{"name": "PLAYER", "text": "..."},
	{"name": "PLAYER", "text": "You're joking, right?"},
	{"name": "OLD MAN", "text": "A LIFETIME SUPPLY!"},
	{"name": "PLAYER", "text": "THAT'S JUST ONE BALL!"},
	{"name": "OLD MAN", "text": "Well, you only need one to play tennis."},
	{"name": "OLD MAN", "text": "You're welcome. Enjoy your prize!"},
	{"name": "PLAYER", "text": "I WANT A REFUND."}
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
	
	var speaker = dialogues[current_line]["name"]
	
	character_name.text = speaker
	
	if speaker == "PLAYER":
		character_name.modulate = Color("#FFD700")
	else:
		character_name.modulate = Color.WHITE
	
	dialogue_text.text = dialogues[current_line]["text"]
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
	SceneTransition.go_to("res://Scenes/Game/ty.tscn")
	print("Ending finished!")
