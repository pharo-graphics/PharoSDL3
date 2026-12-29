"
My subclasses define behavior for specific OS platforms.
"
Class {
	#name : 'OSSDL3Platform',
	#superclass : 'Object',
	#pools : [
		'SDL3Constants'
	],
	#category : 'SDL3-OSWindow-Platforms',
	#package : 'SDL3-OSWindow',
	#tag : 'Platforms'
}

{ #category : 'operations' }
OSSDL3Platform >> afterMainPharoWindowCreated: aOSWindow [
]

{ #category : 'public' }
OSSDL3Platform >> afterSetWindowTitle: aString onWindow: aOSWindow [
]

{ #category : 'operations' }
OSSDL3Platform >> beforeMainPharoWindowClosed: aOSWindow [
]

{ #category : 'operations' }
OSSDL3Platform >> duringHideOrDestroyOf: aBackendWindow do: aBlock [
	"Evaluate aBlock to hide or destroy aBackendWindow.
	Subclasses may override to restore OS focus to the next window when required by the platform."

	aBlock value
]

{ #category : 'public' }
OSSDL3Platform >> initPlatformSpecific [
]

{ #category : 'public' }
OSSDL3Platform >> platformSpecificHandleOf: aOSSDL3BackendWindow [

	^ self subclassResponsibility
]
