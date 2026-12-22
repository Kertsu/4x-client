class_name FourXQuestStep
extends RefCounted
## One goal of a [FourXQuest], with a reward of its own.
##
## Some steps count what the player does, and some ask for levels of buildings and research. Both
## have [member progress] and a [member goal]. Only the second kind has something [member missing].

## Which step of its quest it is, for [method FourXQuests.claim]. The first one is 0.
var index: int

## How far the player is. It can be more than [member goal].
var progress: int
## How much it takes. For a step that asks for levels, that is how many things it asks for. Several
## buildings at one level are one thing.
var goal: int
## What is still missing of the levels it asks for: entries with the reason
## [code]PREREQUISITE_NOT_MET[/code]. Empty for a step that counts.
var missing: Array[FourXMissing] = []

## What the pack promises. A full store takes less.
var reward: FourXReward

## Whether the goal is reached. A step that asks for levels isn't while its quest is locked.
var is_reached: bool
var is_claimed: bool
## Whether the reward can be claimed now.
var is_waiting: bool
