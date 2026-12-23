"
I am an abstract window driver for running OSWindow on top of the SDL3 library.
I provide common event handling, library initialization, window registry, and session management.
My concrete subclasses specialize in specific rendering pipelines (such as software/Form rendering or SDL3 GPU device rendering).
"
Class {
	#name : 'OSSDL3AbstractDriver',
	#superclass : 'OSWindowDriver',
	#traits : 'TSDL3Library',
	#classTraits : 'TSDL3Library classTrait',
	#instVars : [
		'eventMap',
		'eventHandlerChain',
		'eventLoopSession',
		'sdl3Event'
	],
	#classVars : [
		'BackendWindowRegistry',
		'EventLoopProcess',
		'RegistryMutex'
	],
	#pools : [
		'SDL3AllEnumerations',
		'SDL3Constants'
	],
	#category : 'SDL3-OSWindow-Core',
	#package : 'SDL3-OSWindow',
	#tag : 'Core'
}

{ #category : 'accessing' }
OSSDL3AbstractDriver class >> allWindows [
	"Answer all the registered windows."

	^ RegistryMutex critical: [
		BackendWindowRegistry
			ifNil: [ #() ]
			ifNotNil: [
				BackendWindowRegistry keysAndValuesRemove: [ :k :v | v isNil or: [ v isValid not ] ].
				BackendWindowRegistry values ] ]
]

{ #category : 'accessing' }
OSSDL3AbstractDriver class >> eventLoopProcess [
	"Answer the process running the SDL3 event loop."

	^ EventLoopProcess
]

{ #category : 'testing' }
OSSDL3AbstractDriver class >> isAbstract [

	^ self == OSSDL3AbstractDriver
]

{ #category : 'testing' }
OSSDL3AbstractDriver class >> isSuitable [
	"Answer true if the SDL3 library is available on the current platform."

	^ SDL3Library uniqueInstance isAvailable
]

{ #category : 'events' }
OSSDL3AbstractDriver >> afterMainPharoWindowCreated: osWindow [

	OSPlatform current osSDL3Platform
		afterMainPharoWindowCreated: osWindow
]

{ #category : 'events' }
OSSDL3AbstractDriver >> afterSetWindowTitle: aString onWindow: osWindow [

	OSPlatform current osSDL3Platform
		afterSetWindowTitle: aString onWindow: osWindow
]

{ #category : 'window registry' }
OSSDL3AbstractDriver >> backendWindowWithId: aWindowID ifPresent: aBlock [
	"Evaluate aBlock with the valid backend window associated with the given ID."

	^ RegistryMutex critical: [
		BackendWindowRegistry at: aWindowID ifPresent: [ :backendWindow |
			backendWindow isValid ifTrue: [ aBlock value: backendWindow ] ] ]
]

{ #category : 'events' }
OSSDL3AbstractDriver >> beforeMainPharoWindowClosed: osWindow [

	OSPlatform current osSDL3Platform beforeMainPharoWindowClosed: osWindow
]

{ #category : 'clipboard' }
OSSDL3AbstractDriver >> clipboardText [
	"Answer the current text in the system clipboard."

	^ self ffiLibrary utf8StringFromExternalAddress: self ffiLibrary getClipboardText
]

{ #category : 'clipboard' }
OSSDL3AbstractDriver >> clipboardText: aString [
	"Set the system clipboard text to aString."

	self ffiLibrary setClipboardText: aString
]

{ #category : 'window creation' }
OSSDL3AbstractDriver >> createWindowWithAttributes: attributes osWindow: osWindow [
	"Create a new SDL3 window with the given attributes and associate it with osWindow."

	^ RegistryMutex critical: [
		| aBackendWindow |
		aBackendWindow := OSSDL3BackendWindow fromAttributes: attributes for: osWindow driver: self.
		self prepareBackendWindow: aBackendWindow.
		self registerWindow: aBackendWindow.
		aBackendWindow ]
]

{ #category : 'events-processing' }
OSSDL3AbstractDriver >> deliverEvent: osEvent windowID: windowID [
	"Dispatch the mapped SDL3 event to the appropriate window or as a global event."

	self backendWindowWithId: windowID ifPresent: [ :backendWindow |
		osEvent deliverForOSSDL3BackendWindow: backendWindow ]
]

{ #category : 'events-processing' }
OSSDL3AbstractDriver >> deliverGlobalEvent: osEvent [
	"Global events are delivered to each window"

	RegistryMutex critical: [
		"Iterate a snapshot copy so reentrant handlers that open or close windows do not mutate BackendWindowRegistry during iteration."
		BackendWindowRegistry values do: [ :window |
			(window isNotNil and: [ window isValid ]) ifTrue: [
				window osWindow deliverGlobalEvent: osEvent ] ] ]
]

{ #category : 'system startup' }
OSSDL3AbstractDriver >> ensureEventLoop [
	"Ensure that the SDL3 event loop process is running."

	"A dead process can linger across image sessions or crashes without being nilled.
	Only a living, non-terminated process indicates an active event loop."
	(EventLoopProcess isNotNil and: [ EventLoopProcess isTerminated not ])
		ifTrue: [ ^ self ].

	self shutDownEventLoop.
	self startUpEventLoop
]

{ #category : 'events-processing' }
OSSDL3AbstractDriver >> handlePendingSDL3Events [

	[  eventLoopSession == Smalltalk session and: [
		self ffiLibrary pollEvent: sdl3Event ] ] whileTrue: [
			[  | mappedEvent |
				mappedEvent := eventMap value: sdl3Event.
				eventHandlerChain handle: mappedEvent 
			] on: UnhandledException
			  do: [ :exception |
					"Keep running event handling despite a
					(hopefully isolated) error."
					exception freeze.
					[ exception debug ] fork ] ]
]

{ #category : 'initialization' }
OSSDL3AbstractDriver >> initialize [

	super initialize.

	self initializeEventHandlerChain.
	self initializeWindowMap.
	self initializeSDL3Library
]

{ #category : 'initialization' }
OSSDL3AbstractDriver >> initializeEventHandlerChain [

	eventHandlerChain :=
		OSSDL3InterruptHandler new
			nextHandler:
				(OSSDL3FocusHandler new
					driver: self;
					nextHandler: 
						(OSSDL3PasteHandler new
							nextHandler: 
								(OSSDL3DeliverOSEventHandler new
									driver: self;
									yourself);
							yourself);
					yourself)
			yourself
]

{ #category : 'initialization' }
OSSDL3AbstractDriver >> initializeSDL3Library [

	"Log to stderr, if debug is enabled"
	OSSDL3SystemSettings debugEnabled ifTrue: [
		self ffiLibrary setLogPriorities: SDL_LOG_PRIORITY_TRACE ].

	self ffiLibrary
		setHintName: SDL_HINT_VIDEO_ALLOW_SCREENSAVER value: '1';
		setHintName: SDL_HINT_NO_SIGNAL_HANDLERS value: '1';
		setHintName: SDL_HINT_MOUSE_FOCUS_CLICKTHROUGH value: '1'.

	"Enable inline IME preedit (SDL_EVENT_TEXT_EDITING -> OSTextEditingEvent) on
	Windows (IMM32) and Linux (XIM, IBus, Fcitx), while keeping native OS candidate
	popups (omit 'candidates'). Ignored on macOS and Wayland, which always emit
	text editing events."
	self ffiLibrary
		setHintName: SDL_HINT_IME_IMPLEMENTED_UI
		value: 'composition'.

	"We add 'hide_numpad' to SDL_HINT_KEYCODE_OPTIONS´s default value.
	This way, the numpad keysyms will be translated into their non-numpad versions based on the current NumLock state.
	For example, SDLK_KP_4 would become SDLK_4 if SDL_KMOD_NUM is set in the event modifiers, and SDLK_LEFT if it is unset."
	self ffiLibrary
		setHintName: SDL_HINT_KEYCODE_OPTIONS
		value: 'french_numbers,latin_letters,hide_numpad'.

	OSPlatform current osSDL3Platform initPlatformSpecific.

	self ffiLibrary assertSuccess: (self ffiLibrary init: SDL_INIT_VIDEO)
]

{ #category : 'initialization' }
OSSDL3AbstractDriver >> initializeWindowMap [
	"Initialize the map used to track active windows."

	BackendWindowRegistry ifNil: [
		BackendWindowRegistry := WeakValueDictionary new ].

	"Use a reentrant Mutex so nested registry lookups or synchronous close cannot deadlock."
	RegistryMutex ifNil: [
		RegistryMutex := Mutex new ]
]

{ #category : 'accessing' }
OSSDL3AbstractDriver >> newFormRenderer: form backendWindow: aBackendWindow [

	^ self subclassResponsibility
]

{ #category : 'window creation' }
OSSDL3AbstractDriver >> prepareBackendWindow: aBackendWindow [
	"Hook for subclasses to prepare the window before registration."

	^ self
]

{ #category : 'window registry' }
OSSDL3AbstractDriver >> registerWindow: aBackendWindow [
	"Register aBackendWindow in the window map and bind it to this driver."

	aBackendWindow driver: self.
	BackendWindowRegistry at: aBackendWindow windowId put: aBackendWindow
]

{ #category : 'events-processing' }
OSSDL3AbstractDriver >> runEventLoop [
	"The main loop for polling and handling pending SDL3 events."

	[
		eventLoopSession := Smalltalk session. "Store which session is valid for us"
		sdl3Event := SDL3Event new. "Reuse this object along this session"
		eventMap := SDL3EventMap new. "Maps SDL3Event (a C union) to SDL3MappedEvent"

		[ self handlePendingSDL3Events.
		self waitUntilNextEventLoopIteration ] doWhileTrue: [ eventLoopSession == Smalltalk session ]
	] ensure: [ EventLoopProcess := nil ]
]

{ #category : 'window registry' }
OSSDL3AbstractDriver >> selectWindow: selectBlock thenDo: doBlock [

	RegistryMutex critical: [
		BackendWindowRegistry valuesDo: [ :each |
			(selectBlock value: each) ifTrue: [ doBlock value: each ] ] ]
]

{ #category : 'system startup' }
OSSDL3AbstractDriver >> shutDown: quitting [
	"Reset WindowMap and others, otherwise there will be handlers remaining on restart"

	quitting ifTrue: [
		BackendWindowRegistry := nil ].

	self shutDownEventLoop
]

{ #category : 'system startup' }
OSSDL3AbstractDriver >> shutDownEventLoop [
	"Kills the current event loop, if any"

	EventLoopProcess ifNil: [ ^ self ].
	EventLoopProcess terminate.
	EventLoopProcess := nil
]

{ #category : 'system startup' }
OSSDL3AbstractDriver >> startUp: resuming [

	resuming 
		ifTrue: [
			self shutDownEventLoop.
			self startUpEventLoop ]
		ifFalse: [
			self ensureEventLoop ]
]

{ #category : 'system startup' }
OSSDL3AbstractDriver >> startUpEventLoop [
	"Create a new event loop.
	Precondition: there is no pre-existing event loop"

	EventLoopProcess ifNotNil: [
		self error: self className, ': Cannot launch another event loop' ].

	EventLoopProcess :=
		[ self runEventLoop ]
			forkAt: Processor lowIOPriority
			named: self className, ' event loop'
]

{ #category : 'window registry' }
OSSDL3AbstractDriver >> unregisterWindowWithId: aWindowID [
	"Remove the window with the given ID from the window map."

	self unregisterWindowWithId: aWindowID during: [ ]
]

{ #category : 'window registry' }
OSSDL3AbstractDriver >> unregisterWindowWithId: aWindowID during: aBlock [
	"Remove the window from the map and run cleanup under RegistryMutex so concurrent event delivery cannot use destroyed handles."

	RegistryMutex critical: [
		BackendWindowRegistry removeKey: aWindowID ifAbsent: [ ].
		aBlock value ]
]

{ #category : 'events-processing' }
OSSDL3AbstractDriver >> waitUntilNextEventLoopIteration [

	^ self subclassResponsibility
]
