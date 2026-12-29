"
I execute specific operations on SDL for OSX
"
Class {
	#name : 'OSSDL3MacOSXPlatform',
	#superclass : 'OSSDL3Platform',
	#category : 'SDL3-OSWindow-Platforms',
	#package : 'SDL3-OSWindow',
	#tag : 'Platforms'
}

{ #category : 'public' }
OSSDL3MacOSXPlatform >> afterSetWindowTitle: aString onWindow: aOSWindow [

	| nsString |
	nsString := self objc nsStringOf: aString.

	self objc
		sendMessage: (self objc lookupSelector: 'setTitleWithRepresentedFilename:')
		to: aOSWindow platformSpecificHandle
		with: nsString.

	self objc release: nsString
]

{ #category : 'operations' }
OSSDL3MacOSXPlatform >> duringHideOrDestroyOf: aBackendWindow do: aBlock [
	"Work around an SDL3 Cocoa bug where SDL_DestroyWindow calls SDL_HideWindow
	([nswindow orderOut:nil]) before [nswindow close], resigning key status before
	SDL3AppDelegate>>windowWillClose: can transfer focus to the next window in z-order."

	| hadInputFocus |
	hadInputFocus := aBackendWindow hasInputFocus.
	aBlock value.
	hadInputFocus ifTrue: [ self focusNextWindow ]
]

{ #category : 'private' }
OSSDL3MacOSXPlatform >> focusNextWindow [
	"Mirror SDL's windowWillClose: behavior when the app is active and no window is key."

	| objc sharedApp orderedWindows count selObjectAtIndex selIsVisible selIsMiniaturized selCanBecomeKey selIsOnActiveSpace |
	objc := self objc.
	sharedApp := objc sharedApplication.
	(sharedApp isNil or: [ sharedApp isNull ]) ifTrue: [ ^ self ].
	(self objcSendBoolMessage: (objc lookupSelector: 'isActive') to: sharedApp) ifFalse: [ ^ self ].
	(objc sendMessage: (objc lookupSelector: 'keyWindow') to: sharedApp) isNull ifFalse: [ ^ self ].

	orderedWindows := objc sendMessage: (objc lookupSelector: 'orderedWindows') to: sharedApp.
	(orderedWindows isNil or: [ orderedWindows isNull ]) ifTrue: [ ^ self ].

	count := self objcSendUIntMessage: (objc lookupSelector: 'count') to: orderedWindows.
	count = 0 ifTrue: [ ^ self ].

	selObjectAtIndex := objc lookupSelector: 'objectAtIndex:'.
	selIsVisible := objc lookupSelector: 'isVisible'.
	selIsMiniaturized := objc lookupSelector: 'isMiniaturized'.
	selCanBecomeKey := objc lookupSelector: 'canBecomeKeyWindow'.
	selIsOnActiveSpace := objc lookupSelector: 'isOnActiveSpace'.

	0 to: count - 1 do: [ :index |
		| candidate |
		candidate := self objcSendMessage: selObjectAtIndex to: orderedWindows withUInt: index.
		(candidate isNull not
			and: [ (self objcSendBoolMessage: selIsVisible to: candidate)
			and: [ (self objcSendBoolMessage: selIsMiniaturized to: candidate) not
			and: [ (self objcSendBoolMessage: selCanBecomeKey to: candidate)
			and: [ self objcSendBoolMessage: selIsOnActiveSpace to: candidate ] ] ] ])
			ifTrue: [
				objc
					sendMessage: (objc lookupSelector: 'makeKeyAndOrderFront:')
					to: candidate
					with: ExternalAddress null.
				^ self ] ]
]

{ #category : 'public' }
OSSDL3MacOSXPlatform >> initPlatformSpecific [

	| sharedApplication |
	sharedApplication := self objc sharedApplication.
	
	self objc
		sendMessage: (self objc lookupSelector: 'finishLaunching')
		to: sharedApplication.

	SDLOSXPharoMenu uniqueInstance installInOSXWindow.

	"Enable AppleMomentumScrollSupported"
	SDL3Library uniqueInstance setHintName: SDL_HINT_MAC_SCROLL_MOMENTUM value: '1'

]

{ #category : 'private' }
OSSDL3MacOSXPlatform >> objc [

	^ ObjCLibrary uniqueInstance
]

{ #category : 'private' }
OSSDL3MacOSXPlatform >> objcSendBoolMessage: aSelector to: aReceiver [

	^ self
		ffiCall: #(bool objc_msgSend(void* aReceiver, void* aSelector))
		module: ObjCLibrary
]

{ #category : 'private' }
OSSDL3MacOSXPlatform >> objcSendMessage: aSelector to: aReceiver withUInt: anIndex [

	^ self
		ffiCall: #(void* objc_msgSend(void* aReceiver, void* aSelector, size_t anIndex))
		module: ObjCLibrary
]

{ #category : 'private' }
OSSDL3MacOSXPlatform >> objcSendUIntMessage: aSelector to: aReceiver [

	^ self
		ffiCall: #(size_t objc_msgSend(void* aReceiver, void* aSelector))
		module: ObjCLibrary
]

{ #category : 'public' }
OSSDL3MacOSXPlatform >> platformSpecificHandleOf: aOSSDL3BackendWindow [

	^ aOSSDL3BackendWindow sdlWindow propertyGroup
		pointerAt: SDL_PROP_WINDOW_COCOA_WINDOW_POINTER
		ifAbsent: nil
]
