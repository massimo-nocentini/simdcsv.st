"
I test `nextBatch`, `skipFailed`, `canSkipFailed`, `isClosed` and `firstBatchBytes:` of `SimdCSVReader`: the batches give the records and the errors that `next` gives one by one, in the same order, for every kind of source, error and batch size.
"
Class {
	#name : 'SimdCSVBatchTest',
	#superclass : 'SimdCSVReadingTestCase',
	#category : 'SimdCSV-Tests-Tests',
	#package : 'SimdCSV-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
SimdCSVBatchTest >> byteSourcesOf: aByteArray do: aBlock [
	"Evaluate aBlock with each kind of source of the bytes, and its name"

	| file |
	aBlock value: aByteArray value: 'ByteArray'.
	aBlock value: aByteArray readStream value: 'ReadStream of bytes'.
	aBlock value: (SimdCSVTestStream on: aByteArray) value: 'binary stream'.
	aBlock value: (SimdCSVTestStream on: aByteArray sizes: #( 3 )) value: 'binary stream of 3 bytes a read'.
	file := FileSystem memory / 'source.csv'.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: aByteArray ].
	aBlock value: file value: 'FileReference'
]

{ #category : 'helpers' }
SimdCSVBatchTest >> fixtures [
	"Name, text (a String, or a ByteArray read as bytes only), configuration of the reader, and the class of an error that it must signal, or nil"

	| count bad many |
	count := self largeSize: 3000.
	bad := count // 3 min: 997.
	many := (1 to: count) collect: [ :i |
		        i \\ bad = 0
			        ifTrue: [ i printString , ',x,"q' , String lf , 'q",4' ]
			        ifFalse: [ i printString , ',' , (i * 3) printString , ',name' , i printString ] ].
	^ {
		  { 'lenient'. self lines: #( 'a,b' '"c' 'd",e' '' 'f' ',,' '"g""h",i,j' ). [ :reader | ]. nil }.
		  { 'lenient, width declared'. self lines: #( 'a,b' 'c' 'd,e,f' '' ). [ :reader | reader fieldCount: 2 ]. nil }.
		  { 'conversion'. self lines: #( 'trip_id,stop_sequence' 'x,1' '"y' 'z",12abc' 'w,3' 'v,x' 'u,5' ). [ :reader | reader skipHeader; addField; addIntegerField ]. SimdCSVConversionError }.
		  { 'conversion by name'. self lines: #( 'a,b' '1,true' '2,yes' '3,false' '4,no' '5,true' ). [ :reader | reader readHeader; column: #b as: #boolean; column: #a as: #integer ]. SimdCSVConversionError }.
		  { 'conversion of objects'. self lines: #( 'n' '1' 'x' '3' '4.5' ). [ :reader | reader skipHeader; recordClass: Dictionary; addIntegerFieldAt: #n ]. SimdCSVConversionError }.
		  { 'ifInvalid and nullTexts'. self lines: #( '1' 'n/a' 'x' '4' ). [ :reader | reader nullTexts: #( 'n/a' ); ifInvalid: [ :text | -1 ]; addIntegerField ]. nil }.
		  { 'converter'. self lines: #( '1' '2' 'boom' '4' 'boom' '6' ). [ :reader | reader addFieldConverter: [ :text | text = 'boom' ifTrue: [ self error: 'boom' ]. text size ] ]. Error }.
		  { 'invalid UTF-8'. #[ 97 10 34 10 34 44 98 195 40 10 99 44 100 10 255 10 101 ]. [ :reader | ]. SimdCSVInvalidEncoding }.
		  { 'UTF-16'. #[ 255 254 97 0 ]. [ :reader | ]. SimdCSVInvalidEncoding }.
		  { 'strict quotes'. self lines: #( 'a,b' '"c' 'd",e"f' 'g,h' '"a" ,b' 'i' 'b,"c' 'd' ). [ :reader | reader beStrictQuoting ]. SimdCSVQuoteError }.
		  { 'strict counts'. self lines: #( 'a,b,c' '1,"' '",3' '4,5,6,7' '8,9,10' '1' '2,3,4' ). [ :reader | reader beStrict ]. SimdCSVFieldCountMismatch }.
		  { 'strict counts, typed'. self lines: #( '1,2' '3' '4,5' '6,7,8' '9,10' ). [ :reader | reader beStrict; addIntegerField; addIntegerField ]. SimdCSVFieldCountMismatch }.
		  { 'record too long'. self lines: #( 'a,b' 'c,"d' 'e","fghijklmnopqrstuvw' 'x,y' ). [ :reader | reader maxRecordBytes: 14 ]. SimdCSVResourceError }.
		  { 'too many fields'. self lines: { 'a'. String new: 1024 withAll: $,. 'b' }. [ :reader | reader maxFields: 1024 ]. SimdCSVResourceError }.
		  { 'many, lenient'. self lines: many. [ :reader | ]. nil }.
		  { 'many, strict'. self lines: many. [ :reader | reader beStrict ]. SimdCSVFieldCountMismatch }.
		  { 'many, typed'. self lines: many. [ :reader | reader addIntegerField; addIntegerField; addField ]. SimdCSVConversionError } }
]

{ #category : 'helpers' }
SimdCSVBatchTest >> traceOf: aReader by: aBlock [
	"The records and the errors (their classes and texts) that aBlock, of aReader and of the collection that it adds the records to, reads; each error is passed with skipFailed, and the reading goes on"

	| trace errors |
	trace := OrderedCollection new.
	errors := 0.
	[ aBlock value: aReader value: trace ]
		on: Error
		do: [ :error |
			trace add: error class -> error messageText.
			errors := errors + 1.
			errors < 10000 ifFalse: [ ^ trace add: #tooManyErrors ].
			aReader skipFailed.
			error retry ].
	^ trace asArray
]

{ #category : 'helpers' }
SimdCSVBatchTest >> byNext [
	^ [ :reader :trace |
	  | record |
	  [ (record := reader next) notNil ] whileTrue: [ trace add: record ] ]
]

{ #category : 'helpers' }
SimdCSVBatchTest >> byBatch [
	^ [ :reader :trace |
	  | batch |
	  [ (batch := reader nextBatch) notNil ] whileTrue: [
		  self deny: batch isEmpty.
		  self assert: batch class equals: Array.
		  trace addAll: batch ].
	  self assert: reader nextBatch equals: nil ]
]

{ #category : 'helpers' }
SimdCSVBatchTest >> twoSourcesOf: text do: aBlock [
	"Evaluate aBlock with two sources of each kind of text, a String or a ByteArray read as bytes only, and the name of the kind"

	| collect ones others |
	collect := [
	           | sources |
	           sources := OrderedCollection new.
	           text isString
		           ifTrue: [ self sourcesOf: text do: [ :source :name | sources add: name -> source ] ]
		           ifFalse: [ self byteSourcesOf: text do: [ :source :name | sources add: name -> source ] ].
	           sources ].
	ones := collect value.
	others := collect value.
	ones with: others do: [ :one :other | aBlock value: one value value: other value value: one key ]
]

{ #category : 'tests' }
SimdCSVBatchTest >> testNextBatchIsNext [
	"For each fixture, source and batch size, nextBatch gives what next gives"

	self fixtures do: [ :fixture |
		| name text configure errorClass |
		name := fixture first.
		text := fixture second.
		configure := fixture third.
		errorClass := fixture fourth.
		(text size < 1000
			 ifTrue: [ #( #( nil nil ) #( 7 3 ) #( 64 1 ) #( 4096 64 ) ) ]
			 ifFalse: [ #( #( nil nil ) #( 4096 64 ) #( 512 7 ) ) ]) do: [ :sizes |
			self twoSourcesOf: text do: [ :one :other :sourceName |
				| make byNext byBatch |
				make := [ :source |
				        | reader |
				        reader := self reader: source.
				        sizes first ifNotNil: [ :size | reader batchBytes: size ].
				        sizes second ifNotNil: [ :size | reader firstBatchBytes: size ].
				        configure value: reader.
				        reader ].
				byNext := self traceOf: (make value: one) by: self byNext.
				byBatch := self traceOf: (make value: other) by: self byBatch.
				self
					assert: byBatch = byNext
					description: [ name , ', ' , sourceName , ', batch ' , sizes printString , ': ' , byBatch printString , ' instead of ' , byNext printString ].
				self deny: (byNext includes: #tooManyErrors) description: name.
				self deny: byNext isEmpty description: name.
				errorClass ifNotNil: [
					self
						assert: (byNext anySatisfy: [ :each | (each isKindOf: Association) and: [ each key includesBehavior: errorClass ] ])
						description: [ name , ', ' , sourceName , ': no ' , errorClass name ] ] ] ] ]
]

{ #category : 'tests' }
SimdCSVBatchTest >> testNextBatchAtTheEnd [
	| reader stream |
	reader := self reader: (self lines: #( 'a' 'b' )).
	self deny: reader isClosed.
	self assert: reader nextBatch equals: #( #( 'a' ) #( 'b' ) ).
	self assert: reader nextBatch equals: nil.
	self assert: reader nextBatch equals: nil.
	self deny: reader isClosed.
	reader close.
	self assert: reader isClosed.
	reader close.
	self assert: reader isClosed.
	self assert: reader nextBatch equals: nil.
	self assert: (self reader: '') nextBatch equals: nil.
	self assert: (self reader: #[  ]) nextBatch equals: nil.
	stream := SimdCSVTestStream on: (self lines: #( 'a' 'b' )) asByteArray.
	reader := self reader: stream.
	self assert: reader nextBatch equals: #( #( 'a' ) #( 'b' ) ).
	reader close.
	self assert: stream isClosed.
	self assert: reader isClosed.
	stream := SimdCSVTestStream on: (self lines: #( 'a' 'b' )) asByteArray.
	reader := self reader: stream.
	reader close.
	self assert: stream isClosed.
	self assert: reader nextBatch equals: nil
]

{ #category : 'tests' }
SimdCSVBatchTest >> testBatchEndsBeforeAnError [
	| reader error |
	reader := self reader: (self lines: #( '1' '2' 'x' '4' )).
	reader addIntegerField.
	self assert: reader nextBatch equals: #( #( 1 ) #( 2 ) ).
	self assert: reader recordNumber equals: 2.
	error := self assert: [ reader nextBatch ] signals: SimdCSVConversionError.
	self assert: error record equals: 3.
	self assert: (self assert: [ reader nextBatch ] signals: SimdCSVConversionError) record equals: 3.
	self assert: reader canSkipFailed.
	reader skipFailed.
	self assert: reader nextBatch equals: #( #( 4 ) ).
	self assert: reader nextBatch equals: nil.
	reader := self reader: (self lines: #( 'a,b' 'c,d' 'e' 'f,g' )).
	reader beStrict.
	self assert: reader nextBatch equals: #( #( 'a' 'b' ) #( 'c' 'd' ) ).
	self assert: (self assert: [ reader nextBatch ] signals: SimdCSVFieldCountMismatch) record equals: 3.
	reader skipFailed.
	self assert: reader nextBatch equals: #( #( 'f' 'g' ) ).
	self assert: reader nextBatch equals: nil
]

{ #category : 'tests' }
SimdCSVBatchTest >> testResumedError [
	"A conversion error that is resumed gives its value to the record, in the batch of the call that signalled it"

	| reader |
	reader := self reader: (self lines: #( '1' '2' 'x' '4' )).
	reader addIntegerField.
	self assert: reader nextBatch equals: #( #( 1 ) #( 2 ) ).
	self assert: ([ reader nextBatch ] on: SimdCSVConversionError do: [ :error | error resume: 0 ]) equals: #( #( 0 ) #( 4 ) ).
	self assert: reader nextBatch equals: nil
]

{ #category : 'tests' }
SimdCSVBatchTest >> testUpToEndBuildsEachRecordOnce [
	"upToEnd does not end its batches at an error: a conversion error that is resumed (the idiom of SimdCSVConversionError's comment) goes on with the same record, whose accessors and converters run once, as before nextBatch was public"

	| lines calls reader rows |
	lines := (1 to: 3000) collect: [ :i | i printString , ',' , (i \\ 7 = 0 ifTrue: [ 'x' ] ifFalse: [ i printString ]) ].
	self sourcesOf: (self lines: lines) do: [ :source :name |
		calls := 0.
		reader := self reader: source.
		reader addFieldConverter: [ :text | calls := calls + 1. text ]; addIntegerField.
		rows := [ reader upToEnd ] on: SimdCSVConversionError do: [ :error | error resume: nil ].
		self assert: rows size = 3000 description: name.
		self assert: calls = 3000 description: name.
		self assert: (rows count: [ :row | row second isNil ]) = (3000 // 7) description: name.
		self assert: (rows collect: [ :row | row first ]) = ((1 to: 3000) collect: [ :i | i printString ]) asArray description: name ]
]

{ #category : 'tests' }
SimdCSVBatchTest >> testSkipFailedWithoutAnError [
	"skipFailed passes nothing when no error was signalled for the next record"

	| reader |
	reader := self reader: (self lines: #( 'a' 'b' )).
	reader skipFailed.
	self assert: reader nextBatch equals: #( #( 'a' ) #( 'b' ) ).
	reader := self reader: (self lines: #( '1' 'x' '3' )).
	reader addIntegerField.
	self assert: reader nextBatch equals: #( #( 1 ) ).
	reader skipFailed.
	self assert: [ reader nextBatch ] signals: SimdCSVConversionError.
	reader skipFailed.
	self assert: reader nextBatch equals: #( #( 3 ) )
]

{ #category : 'tests' }
SimdCSVBatchTest >> testFirstBatchBytes [
	| reader text counting records |
	reader := self reader: 'a'.
	self assert: reader firstBatchBytes equals: 65536.
	self assert: reader batchBytes equals: 1048576.
	self assert: [ reader firstBatchBytes: 0 ] signals: SimdCSVArgumentError.
	self assert: [ reader firstBatchBytes: 1073741825 ] signals: SimdCSVArgumentError.
	self assert: [ reader firstBatchBytes: 1.5 ] signals: SimdCSVArgumentError.
	self assert: [ reader firstBatchBytes: 65536.0 ] signals: SimdCSVArgumentError.
	self assert: [ reader batchBytes: 1.5 ] signals: SimdCSVArgumentError.
	self assert: [ reader batchBytes: 4096 / 3 ] signals: SimdCSVArgumentError.
	self assert: reader firstBatchBytes equals: 65536.
	self assert: reader batchBytes equals: 1048576.
	text := (self lines: ((1 to: 20000) collect: [ :i | (10000000 + i) printString , ',abcdefgh' ])) asByteArray.
	"A first nextBatch indexes the first batch only, and nothing more is read"
	self twoSourcesOf: text do: [ :source :other :name |
		counting := SimdCSVTestCountingBackend on: self backendObject.
		SimdCSVBackend testHook: #backend value: counting.
		reader := self reader: source.
		self assert: reader nextBatch first equals: #( '10000001' 'abcdefgh' ).
		self assert: counting units <= 65536 description: [ name , ': ' , counting units printString ].
		reader close.
		counting := SimdCSVTestCountingBackend on: self backendObject.
		SimdCSVBackend testHook: #backend value: counting.
		reader := self reader: other.
		reader
			firstBatchBytes: 64;
			batchBytes: 1048576.
		records := reader upToEnd.
		self assert: records size equals: 20000.
		self assert: records last equals: #( '10020000' 'abcdefgh' ).
		"64 bytes, twice as many each time: linear"
		name = 'ByteArray' ifTrue: [ self assert: counting indexCalls <= 40 description: [ name , ': ' , counting indexCalls printString ] ].
		self assert: counting units <= (4 * text size) description: [ name , ': ' , counting units printString ] ].
	"A first batch at least as large as the batch is the batch"
	counting := SimdCSVTestCountingBackend on: self backendObject.
	SimdCSVBackend testHook: #backend value: counting.
	reader := self reader: text.
	reader firstBatchBytes: 1048576.
	reader next.
	self assert: counting units equals: text size
]

{ #category : 'tests' }
SimdCSVBatchTest >> testEagerReadsStartInFullBatches [
	"A reader first read by next, atEnd, do:, upToEnd, a header or countRecords reads batches of batchBytes from the start, as before firstBatchBytes existed (starting small made eager reads of 256 KiB to 1 MiB files 2-6 % slower); a first nextBatch, startSmall or firstBatchBytes: begin with firstBatchBytes"

	| text file sources run full reads |
	text := (self lines: ((1 to: 20000) collect: [ :i | (10000000 + i) printString , ',abcdefgh' ])) asByteArray.
	file := FileSystem memory / 'eager.csv'.
	file binaryWriteStreamDo: [ :stream | stream nextPutAll: text ].
	sources := { 'ByteArray' -> text. 'FileReference' -> file }.
	"the index calls and the units indexed of a read, after a configuration"
	run := [ :source :configure :read |
	       | counting reader |
	       counting := SimdCSVTestCountingBackend on: self backendObject.
	       SimdCSVBackend testHook: #backend value: counting.
	       reader := self reader: source.
	       configure value: reader.
	       read value: reader.
	       reader close.
	       { counting indexCalls. counting units } ].
	full := [ :reader | reader firstBatchBytes: reader batchBytes ].
	reads := {
		         ('next' -> [ :reader | reader next; next ]).
		         ('atEnd' -> [ :reader | reader atEnd ]).
		         ('do:' -> [ :reader | reader do: [ :each | ] ]).
		         ('upToEnd' -> [ :reader | reader upToEnd ]).
		         ('skipHeader, upToEnd' -> [ :reader | reader skipHeader; upToEnd ]).
		         ('readHeader, next' -> [ :reader | reader readHeader; next ]).
		         ('typed upToEnd' -> [ :reader | reader addIntegerField; addField; upToEnd ]).
		         ('countRecords' -> [ :reader | reader countRecords ]).
		         ('next, nextBatch' -> [ :reader | reader next; nextBatch ]) }.
	sources do: [ :source |
		reads do: [ :read |
			| answer |
			answer := run value: source value value: [ :reader | ] value: read value.
			self
				assert: answer = (run value: source value value: full value: read value)
				description: [ source key , ', ' , read key , ': ' , answer printString ].
			self assert: answer first <= 2 description: [ source key , ', ' , read key , ': ' , answer printString ] ].
		"a first nextBatch, startSmall before a header, or firstBatchBytes:, start small"
		#( #( #yourself #nextBatch ) #( #startSmall #skipHeader #next ) #( #startSmall #nextBatch ) #( #firstBatchBytes: #next ) ) do: [ :steps |
			| answer |
			answer := run
				          value: source value
				          value: [ :reader | steps first = #firstBatchBytes: ifTrue: [ reader firstBatchBytes: 65536 ] ifFalse: [ reader perform: steps first ] ]
				          value: [ :reader | steps allButFirst do: [ :selector | reader perform: selector ] ].
			self assert: answer second <= 65536 description: [ source key , ', ' , steps printString , ': ' , answer printString ] ].
		"read to the end, a first nextBatch grows its batches: more index calls than in full batches"
		self assert: (run value: source value value: [ :reader | ] value: self byBatchOnly) first > (run value: source value value: full value: self byBatchOnly) first ]
]

{ #category : 'helpers' }
SimdCSVBatchTest >> byBatchOnly [
	^ [ :reader | [ reader nextBatch notNil ] whileTrue ]
]

{ #category : 'tests' }
SimdCSVBatchTest >> testConverterThatClosesOrPasses [
	"An accessor or a converter that closes the reader, or passes records (skip, skipFailedRecord), does not lose or repeat records, nor leave a nil in a batch, read by next, nextBatch or upToEnd"

	| text make byNext byBatch byUpToEnd |
	text := self lines: ((1 to: 10) collect: [ :i | i printString , ',v' , i printString ]).
	make := [ :action |
	        | reader |
	        reader := self reader: text.
	        reader
		        addFieldConverter: [ :field |
			        field = '3' ifTrue: [ action value: reader ].
			        field asNumber ];
		        addField.
	        reader ].
	byNext := [ :reader | Array streamContents: [ :out | | record | [ (record := reader next) notNil ] whileTrue: [ out nextPut: record ] ] ].
	byBatch := [ :reader | Array streamContents: [ :out | | batch | [ (batch := reader nextBatch) notNil ] whileTrue: [ self deny: (batch includes: nil). out nextPutAll: batch ] ] ].
	byUpToEnd := [ :reader | reader upToEnd ].
	"close at record 3: the records up to it, then the end"
	{ byNext. byBatch. byUpToEnd } do: [ :read |
		| reader |
		reader := make value: [ :r | r close ].
		self assert: (read value: reader) equals: ((1 to: 3) collect: [ :i | { i. 'v' , i printString } ]).
		self assert: reader isClosed.
		self assert: reader next equals: nil.
		self assert: reader nextBatch equals: nil ].
	"skip at record 3 passes the record being read, which is answered: every record once, in order"
	{ byNext. byBatch. byUpToEnd } do: [ :read |
		self assert: (read value: (make value: [ :r | r skip ])) equals: ((1 to: 10) collect: [ :i | { i. 'v' , i printString } ]) ].
	"skip: 2 at record 3 passes it and record 4"
	{ byNext. byBatch. byUpToEnd } do: [ :read |
		self
			assert: (read value: (make value: [ :r | r skip: 2 ]))
			equals: (#( 1 2 3 5 6 7 8 9 10 ) collect: [ :i | { i. 'v' , i printString } ]) ]
]

{ #category : 'tests' }
SimdCSVBatchTest >> testFirstBatchBytesKeepsTheRecords [
	"Every first batch gives the same records, from every source"

	| text expected |
	text := self lines: ((1 to: 300) collect: [ :i | i printString , ',"' , (String new: i \\ 37 withAll: $q) , String lf , '",é' ]).
	expected := (self reader: text) upToEnd.
	self assert: expected size equals: 300.
	#( 1 2 3 7 64 4096 65536 1048576 ) do: [ :first |
		self sourcesOf: text do: [ :source :name |
			| records |
			records := (self reader: source)
				           batchBytes: 4096;
				           firstBatchBytes: first;
				           upToEnd.
			self assert: records = expected description: [ name , ', first batch ' , first printString ] ] ]
]
