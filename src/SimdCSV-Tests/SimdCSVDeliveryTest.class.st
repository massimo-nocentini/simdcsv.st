"
I test that records, the errors in their place and the work that is done for them come in the order of the text: errors at the first, a middle and the last record of a batch, repeated and passed, conversions that are resumed, and configurations that change.
"
Class {
	#name : 'SimdCSVDeliveryTest',
	#superclass : 'SimdCSVReadingTestCase',
	#category : 'SimdCSV-Tests-Tests',
	#package : 'SimdCSV-Tests',
	#tag : 'Tests'
}

{ #category : 'helpers' }
SimdCSVDeliveryTest >> batchSizes [
	"In one batch, and in many"

	^ #( 1048576 1 7 64 )
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> assertFailing: aString at: bad of: total class: aClass with: aBlock [
	"The reader of aString, configured by aBlock, answers the records before the one numbered bad, fails there with aClass again and again, and after skipFailedRecord answers the others"

	self batchSizes do: [ :size |
		self sourcesOf: aString do: [ :source :name |
			| reader numbers |
			reader := self reader: source.
			reader batchBytes: size.
			aBlock value: reader.
			numbers := OrderedCollection new.
			self assert: [ reader do: [ :row | numbers add: row first asInteger ] ] signals: aClass.
			self assert: numbers asArray equals: (1 to: bad - 1) asArray.
			self deny: reader atEnd.
			self assert: reader recordNumber equals: bad - 1.
			3 timesRepeat: [ self assert: [ reader next ] signals: aClass ].
			reader skipFailedRecord.
			self assert: reader recordNumber equals: bad.
			reader do: [ :row | numbers add: row first asInteger ].
			self assert: numbers asArray equals: ((1 to: total) reject: [ :each | each = bad ]).
			reader skipFailedRecord.
			self assert: reader recordNumber equals: total ] ]
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> numbered: total with: aString at: bad [
	"The lines 'n,n', but aString for the one numbered bad, and a quoted line end here and there"

	^ String streamContents: [ :out |
		  1 to: total do: [ :i |
			  out nextPutAll: (i = bad
					   ifTrue: [ aString ]
					   ifFalse: [
						   i \\ 3 = 0
							   ifTrue: [ i printString , ',"' , i printString , '"' ]
							   ifFalse: [ i printString , ',' , i printString ] ]).
			  i = total ifFalse: [ out lf ] ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testQuoteErrorAtEveryRecord [
	#( 1 2 5 9 10 ) do: [ :bad |
		self assertFailing: (self numbered: 10 with: '7,x"y' at: bad) at: bad of: 10 class: SimdCSVQuoteError with: [ :reader | reader beStrictQuoting ].
		self assertFailing: (self numbered: 10 with: '"7"z,"x' , String lf , 'y"' at: bad) at: bad of: 10 class: SimdCSVQuoteError with: [ :reader | reader beStrictQuoting ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testMismatchAtEveryRecord [
	#( 1 2 5 9 10 ) do: [ :bad | self assertFailing: (self numbered: 10 with: '1,2,"3' , String lf , '"' at: bad) at: bad of: 10 class: SimdCSVFieldCountMismatch with: [ :reader | reader beStrict; fieldCount: 2 ] ].
	#( 2 5 9 10 ) do: [ :bad | self assertFailing: (self numbered: 10 with: '1' at: bad) at: bad of: 10 class: SimdCSVFieldCountMismatch with: [ :reader | reader beStrict ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConversionErrorAtEveryRecord [
	#( 1 2 5 9 10 ) do: [ :bad | self assertFailing: (self numbered: 10 with: '1,x' at: bad) at: bad of: 10 class: SimdCSVConversionError with: [ :reader | reader addIntegerField; addIntegerField ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testEncodingErrorAtEveryRecord [
	#( 1 2 5 9 10 ) do: [ :bad |
		| bytes reader numbers |
		bytes := (self numbered: 10 with: '1,#' at: bad) asByteArray.
		bytes at: (bytes indexOf: $# asInteger) put: 255.
		self batchSizes do: [ :size |
			reader := self reader: bytes.
			reader batchBytes: size.
			numbers := OrderedCollection new.
			[ reader atEnd ] whileFalse: [
				[ numbers add: reader next first asInteger ]
					on: SimdCSVInvalidEncoding
					do: [
						self assert: [ reader next ] signals: SimdCSVInvalidEncoding.
						reader skipFailedRecord ] ].
			self assert: numbers asArray equals: ((1 to: 10) reject: [ :each | each = bad ]) ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testErrorsOfSeveralKinds [
	"In the order of the records, also where the index and the builder see them in another one"

	| text reader seen |
	text := self lines: #( '1,1' 'x,1' '2,1,1' '3,3' '4"4,1' 'y,2' '5,5' '6,"6"6' '7,7,7' '8,8' ).
	self batchSizes do: [ :size |
		reader := self reader: text.
		reader batchBytes: size; beStrict; beStrictQuoting; addIntegerField; addIntegerField.
		seen := OrderedCollection new.
		[ reader atEnd ] whileFalse: [
			[ seen add: reader next first ]
				on: SimdCSVError
				do: [ :error |
					seen add: error class.
					reader skipFailedRecord ] ].
		self assert: seen asArray equals: { 1. SimdCSVConversionError. SimdCSVFieldCountMismatch. 3. SimdCSVQuoteError. SimdCSVConversionError. 5. SimdCSVQuoteError. SimdCSVFieldCountMismatch. 8 } ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipPassesWhatIsNotRead [
	"But not a record whose end is not known"

	| reader |
	reader := self reader: (self lines: #( 'x' '1,2,3' '4' '5"' '6' )).
	reader beStrict; beStrictQuoting; addIntegerField.
	reader skip: 2.
	self assert: reader next equals: #( 4 ).
	self assert: [ reader skip ] signals: SimdCSVQuoteError.
	reader skipFailedRecord.
	self assert: reader next equals: #( 6 ).
	self assert: ((self reader: #[ 255 10 97 ]) skip; next) equals: #( 'a' )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipFailedRecordWithoutFailure [
	| reader |
	reader := self reader: (self lines: #( 'a' 'b' )).
	reader skipFailedRecord.
	self assert: reader next equals: #( 'a' ).
	reader skipFailedRecord.
	self assert: reader next equals: #( 'b' ).
	reader skipFailedRecord.
	self assert: reader atEnd.
	reader := self reader: (self lines: #( 'a' 'b' 'c,d' )).
	reader fieldCount: 1; beStrict.
	self assert: reader next equals: #( 'a' ).
	reader skipFailedRecord.
	self assert: reader next equals: #( 'b' ).
	self assert: [ reader next ] signals: SimdCSVFieldCountMismatch
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testUnclosedQuoteIsPassedToTheEnd [
	| reader |
	self batchSizes do: [ :size |
		reader := self reader: (self lines: #( '1' '"2' '3' '4' )).
		reader batchBytes: size; beStrictQuoting.
		self assert: reader next equals: #( '1' ).
		self assert: (self assert: [ reader next ] signals: SimdCSVQuoteError) code equals: 3.
		reader skipFailedRecord.
		self assert: reader atEnd.
		self assert: reader next isNil ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testResourceErrorIsPassedToTheEnd [
	| reader |
	#( 1 4 1048576 ) do: [ :size |
		self sourcesOf: (self lines: #( '1' '2' '345678901234567890' '4' )) do: [ :source :name |
			reader := self reader: source.
			reader batchBytes: size; maxRecordBytes: 12.
			self assert: reader next equals: #( '1' ).
			self assert: reader next equals: #( '2' ).
			2 timesRepeat: [ self assert: [ reader next ] signals: SimdCSVResourceError ].
			reader skipFailedRecord.
			self assert: reader atEnd.
			self assert: reader recordNumber equals: 2.
			self assert: reader upToEnd equals: #(  ) ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testChangedSource [
	"A source that is changed between two batches is no more than an error, which is not passed but to the next record of the index"

	| bytes reader |
	bytes := (self lines: ((1 to: 5000) collect: [ :i | i printString ])) asByteArray.
	reader := self reader: bytes.
	reader skip: 4000.
	bytes replaceFrom: 1 to: bytes size with: (ByteArray new: bytes size withAll: 97) startingAt: 1.
	reader skip: 96.
	2 timesRepeat: [ self assert: [ reader next ] signals: SimdCSVArgumentError text: 'The source was changed while it was read' ].
	self deny: reader atEnd.
	bytes := (self lines: #( 'a' 'b' )) asByteArray.
	self assert: [
		(SimdCSVTable on: bytes) in: [ :table |
			bytes replaceFrom: 1 to: 4 with: #[ 97 97 97 97 ] startingAt: 1.
			table rowAt: 1 ] ] signals: SimdCSVArgumentError
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testQuoteErrorInLongRecord [
	"A record whose end is beyond the limit is passed to the end of the input"

	| text reader |
	text := '1' , String lf , '2"' , (String new: 100 withAll: $x) , String lf , '3'.
	{ text. SimdCSVTestStream on: text asByteArray sizes: #( 9 ) } do: [ :source |
		reader := self reader: source.
		reader
			batchBytes: 10;
			maxRecordBytes: 20;
			beStrictQuoting.
		self assert: reader next equals: #( '1' ).
		self assert: [ reader next ] signals: SimdCSVQuoteError.
		reader skipFailedRecord.
		self assert: reader atEnd ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testHeaderAfterError [
	"The errors that stand before a record are those of the header too"

	| reader |
	reader := self reader: (self lines: #( 'a"' 'b' )).
	reader beStrictQuoting.
	2 timesRepeat: [ self assert: [ reader readHeader ] signals: SimdCSVQuoteError ].
	self assert: [ reader next ] signals: SimdCSVQuoteError.
	reader skipFailedRecord.
	self assert: reader readHeader equals: #( 'b' ).
	reader := self reader: #[ 255 10 97 10 98 ].
	2 timesRepeat: [ self assert: [ reader readHeader ] signals: SimdCSVInvalidEncoding ].
	reader skipFailedRecord.
	self assert: reader readHeader equals: #( 'a' ).
	self assert: reader upToEnd equals: #( #( 'b' ) )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testLimitRaisedAfterError [
	self sourcesOf: (self lines: #( '1' '345678901234567890' '4' )) do: [ :source :name |
		| reader |
		reader := self reader: source.
		reader maxRecordBytes: 12.
		self assert: reader next equals: #( '1' ).
		self assert: [ reader next ] signals: SimdCSVResourceError.
		reader maxRecordBytes: 100.
		self assert: reader upToEnd equals: #( #( '345678901234567890' ) #( '4' ) ) ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testTooManyFields [
	| reader |
	reader := self reader: '1' , String lf , (String new: 1024 withAll: $,) , String lf , '2' , String lf , (String new: 1023 withAll: $,).
	reader maxFields: 1024.
	self assert: reader next equals: #( '1' ).
	2 timesRepeat: [ self assert: (self assert: [ reader next ] signals: SimdCSVResourceError) kind equals: #fields ].
	reader skipFailedRecord.
	self assert: reader atEnd.
	self assert: ((self reader: (String new: 1023 withAll: $,)) maxFields: 1024; next) size equals: 1024
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testResume [
	| rows |
	rows := [ (self reader: (self lines: #( '1,a' 'x,2.5' '3,nan' ))) addIntegerField; addFloatField; upToEnd ]
		        on: SimdCSVConversionError
		        do: [ :error | error resume: error text size negated ].
	self assert: (rows first: 2) equals: #( #( 1 -1 ) #( -1 2.5 ) ).
	rows := [ (self reader: (self lines: #( 'x' '7' ))) recordClass: Dictionary; addIntegerFieldAt: #n; upToEnd ]
		        on: SimdCSVConversionError
		        do: [ :error | error resume: nil ].
	self assert: rows equals: { ({ (#n -> nil) } asDictionary). ({ (#n -> 7) } asDictionary) }
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testResumeOnlyOnce [
	"A record that was made is passed"

	| reader count |
	reader := self reader: (self lines: #( 'x' '7' )).
	reader addIntegerField.
	count := 0.
	[ self assert: reader next equals: #( 0 ) ]
		on: SimdCSVConversionError
		do: [ :error |
			count := count + 1.
			error resume: 0 ].
	self assert: count equals: 1.
	self assert: reader next equals: #( 7 )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testErrorOfConverter [
	"Any error of a converter or an accessor leaves me on the record; what was converted is not converted twice"

	| reader fail |
	fail := true.
	reader := self reader: (self lines: #( 'a,b' 'c,d' )).
	reader
		addFieldConverter: [ :each | each , each ];
		addFieldConverter: [ :each |
			fail ifTrue: [ 1 / 0 ].
			each ].
	2 timesRepeat: [ self should: [ reader next ] raise: ZeroDivide ].
	fail := false.
	self assert: reader next equals: #( 'aa' 'b' ).
	fail := true.
	self should: [ reader next ] raise: ZeroDivide.
	reader skipFailedRecord.
	self assert: reader atEnd.
	reader := self reader: (self lines: #( 'a' 'b' )).
	reader recordClass: SimdCSVTestRecord; addField: [ :record :value | value = 'a' ifTrue: [ 1 / 0 ] ].
	self should: [ reader next ] raise: ZeroDivide.
	reader skipFailedRecord.
	self assert: reader next equals: SimdCSVTestRecord new
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testNothingIsConvertedAhead [
	| log reader |
	log := OrderedCollection new.
	reader := self reader: (self lines: #( 'a' 'b' 'c' )).
	reader addFieldConverter: [ :each |
		log add: each asUppercase.
		each ].
	self deny: reader atEnd.
	self assert: log isEmpty.
	reader do: [ :row | log add: row first ].
	self assert: log asArray equals: #( 'A' 'a' 'B' 'b' 'C' 'c' )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testInvalidIsReachedInOrder [
	"A conversion error is signalled after the block was called for the records before it"

	| log reader |
	log := OrderedCollection new.
	reader := self reader: (self lines: #( '1' '2' 'x' '4' )).
	reader addIntegerField.
	self assert: [ reader do: [ :row | log add: row first ] ] signals: SimdCSVConversionError.
	self assert: log asArray equals: #( 1 2 )
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> firstEvenIn: aReader [
	aReader do: [ :row | row first asInteger even ifTrue: [ ^ row first ] ].
	^ nil
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testNonLocalReturn [
	| reader |
	self batchSizes do: [ :size |
		reader := self reader: (self lines: #( '1' '2' '3' '4' '5' )).
		reader batchBytes: size.
		self assert: (self firstEvenIn: reader) equals: '2'.
		self assert: reader recordNumber equals: 2.
		self assert: reader next equals: #( '3' ).
		self assert: (self firstEvenIn: reader) equals: '4'.
		self assert: (self firstEvenIn: reader) isNil ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testErrorInDo [
	"The record was passed when the block was called"

	| reader |
	reader := self reader: (self lines: #( '1' '2' '3' )).
	self should: [ reader do: [ :row | row first = '2' ifTrue: [ 1 / 0 ] ] ] raise: ZeroDivide.
	self assert: reader next equals: #( '3' )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationAfterNext [
	| text |
	text := self lines: #( '1,"",3' '4,"",6' '7,"",9' 'a,"",c' ).
	self batchSizes do: [ :size |
		self sourcesOf: text do: [ :source :name |
			| reader |
			reader := self reader: source.
			reader batchBytes: size.
			self assert: reader next equals: { '1'. nil. '3' }.
			reader keepQuotedEmpty.
			self assert: reader next equals: #( '4' '' '6' ).
			reader addIntegerField; addIgnoredField; addIntegerField.
			self assert: reader next equals: #( 7 9 ).
			self assert: [ reader next ] signals: SimdCSVConversionError.
			reader ifInvalid: [ :each :record :field |
				{
					each.
					record.
					field } ].
			self assert: reader next equals: #( #( 'a' 4 1 ) #( 'c' 4 3 ) ).
			self assert: reader atEnd ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testWidthAfterNext [
	| reader |
	reader := self reader: (self lines: #( 'a' 'b,c' 'd,e' 'f,g,h' 'i' )).
	self assert: reader next equals: #( 'a' ).
	reader fieldCount: 1.
	self assert: reader next equals: #( 'b' ).
	reader fieldCount: nil; beStrict.
	self assert: reader next equals: #( 'd' 'e' ).
	self assert: [ reader next ] signals: SimdCSVFieldCountMismatch.
	reader fieldCount: 3.
	self assert: reader next equals: #( 'f' 'g' 'h' ).
	self assert: [ reader next ] signals: SimdCSVFieldCountMismatch
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testBeStrictIsOfTheFirstRecordAfterwards [
	"A configuration before the first strict record was answered does not fix the width"

	| reader |
	reader := self reader: (self lines: #( 'a' 'b,c' 'd,e' )).
	reader beStrict.
	self deny: reader atEnd.
	reader skip.
	self deny: reader atEnd.
	reader emptyFieldValue: ''.
	self assert: reader upToEnd equals: #( #( 'b' 'c' ) #( 'd' 'e' ) )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testBeStrictAcrossChanges [
	"The width of the first record that was answered stays; that of one that was not does not"

	| reader |
	reader := self reader: (self lines: #( 'a,b' 'c,d' 'e' )).
	reader beStrict.
	self assert: reader next equals: #( 'a' 'b' ).
	reader emptyFieldValue: ''.
	self assert: reader next equals: #( 'c' 'd' ).
	reader keepQuotedEmpty.
	self assert: [ reader next ] signals: SimdCSVFieldCountMismatch.
	reader := self reader: (self lines: #( 'a,b;c' 'd;e' )).
	reader beStrict.
	self deny: reader atEnd.
	reader separator: $;.
	self assert: reader upToEnd equals: #( #( 'a,b' 'c' ) #( 'd' 'e' ) )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testLinesOverChanges [
	"The line of an error after the dialect was changed, and after a record was passed"

	self batchSizes do: [ :size |
		| reader error |
		reader := self reader: '"a' , String lf , 'b",c' , String lf , '"d' , String lf , String lf , '"' , String lf , 'e;f' , String lf , 'x;1'.
		reader batchBytes: size.
		reader skip: 2.
		reader separator: $;; addIntegerField; addField.
		error := self assert: [ reader next ] signals: SimdCSVConversionError.
		self assert: error record equals: 3.
		self assert: error line equals: 6.
		self assert: error position equals: 15.
		reader skipFailedRecord.
		reader quote: $'.
		error := self assert: [ reader next ] signals: SimdCSVConversionError.
		self assert: error line equals: 7.
		self assert: error position equals: 19 ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testLinesAfterQuoteError [
	self batchSizes do: [ :size |
		| reader error |
		reader := self reader: 'a' , String lf , '"b' , String lf , '"c' , String crlf , 'd' , String crlf , 'x'.
		reader batchBytes: size; beStrictQuoting.
		reader next.
		error := self assert: [ reader next ] signals: SimdCSVQuoteError.
		self assert: error line equals: 2.
		reader skipFailedRecord.
		reader addIntegerField.
		error := self assert: [ reader next ] signals: SimdCSVConversionError.
		self assert: error line equals: 4.
		self assert: error record equals: 3.
		self assert: error position equals: 10 ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testQuoteErrorAtTheEnd [
	| reader |
	{ 'a"' , String cr. 'a"' , String crlf. 'a"' } do: [ :text |
		{ text. text asByteArray. SimdCSVTestStream on: text } do: [ :source |
			reader := self reader: source.
			reader beStrictQuoting.
			self assert: [ reader next ] signals: SimdCSVQuoteError.
			reader skipFailedRecord.
			self assert: reader atEnd.
			self assert: reader recordNumber equals: 1 ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testDialectAfterNext [
	"What is not delivered is indexed again, from the start of the next record"

	| text |
	text := 'a,b' , String crlf , 'c;d,e' , String crlf , '"f;g";h' , String lf , '''i;j'';"k' , String lf , 'l' , String lf , String lf , 'm"'.
	self batchSizes do: [ :size |
		self sourcesOf: text do: [ :source :name |
			| reader |
			reader := self reader: source.
			reader batchBytes: size.
			self assert: reader next equals: #( 'a' 'b' ).
			reader separator: $;.
			self assert: reader next equals: #( 'c' 'd,e' ).
			self assert: reader next equals: #( 'f;g' 'h' ).
			reader quote: $'.
			self assert: reader next equals: #( 'i;j' '"k' ).
			reader skipEmptyLines.
			self assert: reader next equals: #( 'l' ).
			self assert: reader next equals: #( 'm"' ).
			self assert: reader atEnd ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testStrictQuotingAfterNext [
	| reader |
	self batchSizes do: [ :size |
		reader := self reader: (self lines: #( 'a"' 'b"' 'c' )).
		reader batchBytes: size.
		self assert: reader next equals: #( 'a"' ).
		self deny: reader atEnd.
		reader beStrictQuoting.
		self assert: [ reader next ] signals: SimdCSVQuoteError.
		reader dialect: SimdCSVDialect comma.
		self assert: reader next equals: #( 'b"' ).
		self assert: reader next equals: #( 'c' ).
		self assert: reader atEnd ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testRecordNumberOverChanges [
	| reader |
	reader := self reader: (self lines: #( 'h,i' '1,1' '2,2' '3,3' '4,4' )).
	reader readHeader.
	reader next.
	self assert: reader recordNumber equals: 2.
	reader separator: $,.
	self assert: reader recordNumber equals: 2.
	reader next.
	reader addField.
	self assert: reader recordNumber equals: 3.
	reader skip.
	self assert: reader recordNumber equals: 4.
	reader do: [ :row | self assert: reader recordNumber equals: 5 ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testRandomChanges [
	"The records that a reader answers do not depend on harmless configuration messages between them"

	| random |
	random := self random.
	(self largeSize: 100) timesRepeat: [
		| text expected reader rows |
		text := String streamContents: [ :out |
			        (random nextInteger: 60) timesRepeat: [ out nextPut: ('abc,,"' , String crlf , String lf at: (random nextInteger: 9)) ] ].
		expected := self read: text.
		reader := self reader: ((random nextInteger: 2) = 1
				           ifTrue: [ text ]
				           ifFalse: [ SimdCSVTestStream on: text asByteArray sizes: { (random nextInteger: 5). (random nextInteger: 9) } ]).
		reader batchBytes: (random nextInteger: 30).
		rows := OrderedCollection new.
		[ reader atEnd ] whileFalse: [
			(random nextInteger: 5) caseOf: {
					([ 1 ] -> [ reader separator: $, ]).
					([ 2 ] -> [ reader emptyFieldValue: nil ]).
					([ 3 ] -> [ reader batchBytes: (random nextInteger: 30) ]).
					([ 4 ] -> [ reader dialect: reader dialect ]).
					([ 5 ] -> [ reader maxFields: 1023 + (random nextInteger: 10) ]) }.
			rows add: reader next ].
		self assert: rows asArray equals: expected ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testErrorOfStreamIsNotTheEnd [
	"A read that fails can be tried again"

	| stream reader |
	1 to: 8 do: [ :read |
		stream := SimdCSVTestStream on: (self lines: #( 'a,b' 'c,d' 'e,f' )) asByteArray sizes: #( 3 ).
		stream failAt: read.
		reader := self reader: stream.
		self
			assert: (Array streamContents: [ :out |
					 [ [ reader atEnd ] on: Error do: [ :error | error retry ] ] whileFalse: [ out nextPut: reader next ] ])
			equals: #( #( 'a' 'b' ) #( 'c' 'd' ) #( 'e' 'f' ) ) ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipFailedRecordWithoutError [
	"An error that was not signalled is not passed unseen: that of another record is in the handler"

	self batchSizes do: [ :size |
		| reader seen |
		seen := OrderedCollection new.
		reader := self reader: (self lines: #( '1,2' '3,4' '5' '6,7' )).
		reader
			batchBytes: size;
			beStrict.
		[
		reader do: [ :row |
			seen add: row first.
			row first = '3' ifTrue: [ self error: 'of the application' ] ] ]
			on: Error
			do: [ :error |
				seen add: error class.
				reader skipFailedRecord.
				error retry ].
		self assert: seen asArray equals: { '1'. '3'. Error. SimdCSVFieldCountMismatch. '6' } ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipFailedRecordAfterAnotherConfiguration [
	"The error that was signalled is gone: nothing is passed"

	| reader |
	reader := self reader: (self lines: #( 'a' 'x' '2' '3' '4' )).
	reader
		readHeader;
		column: #a as: #integer.
	self assert: [ reader next ] signals: SimdCSVConversionError.
	reader column: #a as: #string.
	self assert: reader next equals: #( 'x' ).
	reader skipFailedRecord.
	self assert: reader next equals: #( '2' ).
	"and so after the record of the error was read otherwise"
	reader := self reader: (self lines: #( 'x' '2' '3' )).
	reader addIntegerField.
	self assert: [ reader next ] signals: SimdCSVConversionError.
	self assert: ([ reader next ]
			 on: SimdCSVConversionError
			 do: [ :error | error resume: 7 ])
		equals: #( 7 ).
	reader skipFailedRecord.
	self assert: reader next equals: #( 2 )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipFailedRecordOfAQuoteError [
	"The error stands also after a configuration that does not touch it"

	| reader |
	reader := self reader: (self lines: #( '1' '2"' '3' )).
	reader beStrictQuoting.
	self assert: reader next equals: #( '1' ).
	self assert: [ reader next ] signals: SimdCSVQuoteError.
	reader emptyFieldValue: ''.
	reader skipFailedRecord.
	self assert: reader next equals: #( '3' )
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testManyErrors [
	"The cost of an error does not grow with its place in the batch. (It was 20 seconds for each of these.)"

	| count bad start |
	count := self largeSize: 20000.
	bad := self lines: ((1 to: count) collect: [ :i | 'n/a,abcdefgh' ]).
	start := Time millisecondClockValue.
	{ [ :reader |
	  reader
		  addIntegerField;
		  addField ].
	[ :reader |
	reader
		fieldCount: 3;
		beStrict ] } do: [ :configuration |
		| reader errors lines |
		errors := 0.
		lines := 0.
		reader := self reader: bad asByteArray.
		configuration value: reader.
		[ reader do: [ :row |  ] ]
			on: SimdCSVParseError
			do: [ :error |
				errors := errors + 1.
				lines := lines + error line.
				reader skipFailedRecord.
				error retry ].
		self assert: errors equals: count.
		self assert: lines equals: count * (count + 1) / 2 ].
	self assert: (Time millisecondsSince: start) < 20000
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testManyResumedErrors [
	| count bad reader lines rows |
	count := self largeSize: 20000.
	bad := self lines: ((1 to: count) collect: [ :i |
			        i \\ 2 = 0
				        ifTrue: [ '"n' , String crlf , 'a",abcdefgh' ]
				        ifFalse: [ 'n/a,abcdefgh' ] ]).
	reader := self reader: bad asByteArray.
	reader
		addIntegerField;
		addField.
	lines := 0.
	rows := nil.
	self
		should: [
			rows := [ reader upToEnd ]
				        on: SimdCSVConversionError
				        do: [ :error |
					        lines := lines + error line.
					        error resume: 0 ] ]
		notTakeMoreThan: 20 seconds.
	self assert: rows size equals: count.
	self assert: (rows allSatisfy: [ :row | row first = 0 ]).
	"1, 2, 4, 5, 7 ..."
	self assert: lines equals: (1 to: count) sum + ((1 to: count) sum: [ :i | i - 1 // 2 ])
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testManyQuoteErrors [
	"A record of irregular quotes is looked for in a small window, not in the batch"

	#( '1,2"2,x' '"1,2"2' ) do: [ :line |
		| count text counting reader errors |
		count := self largeSize: 2000.
		text := (self lines: ((1 to: count) collect: [ :i | line ])) asByteArray.
		counting := SimdCSVTestCountingBackend on: self backendObject.
		SimdCSVBackend testHook: #backend value: counting.
		reader := self reader: text.
		reader beStrictQuoting.
		errors := 0.
		[ reader atEnd ] whileFalse: [
			[ reader next ]
				on: SimdCSVQuoteError
				do: [ :error |
					errors := errors + 1.
					self assert: error line equals: errors.
					reader skipFailedRecord ] ].
		self assert: errors equals: count.
		self assert: counting indexCalls <= (2 * count + 2).
		"each time the whole of the rest, which ends at the error, and 4 KiB"
		self assert: counting units <= (count * (text size // 2 + 4096) + (2 * text size)) ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testLongQuoteError [
	"The record of irregular quotes is longer than the window, and than a batch"

	#( 1 100 5000 1048576 ) do: [ :size |
		| reader |
		reader := self reader: 'a"b' , (String new: 20000 withAll: $x) , ',' , String lf , 'c' , String lf , 'd"' , (String new: 9000 withAll: $,).
		reader
			batchBytes: size;
			beStrictQuoting.
		self assert: [ reader next ] signals: SimdCSVQuoteError.
		reader skipFailedRecord.
		self assert: reader next equals: #( 'c' ).
		self assert: (self assert: [ reader next ] signals: SimdCSVQuoteError) line equals: 3.
		reader skipFailedRecord.
		self assert: reader atEnd ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testSkipBuildsNothing [
	"Neither skip nor atEnd builds rows, which with beStrict were built again after each"

	| counting reader |
	counting := SimdCSVTestCountingBackend on: self backendObject.
	SimdCSVBackend testHook: #backend value: counting.
	reader := self reader: (self lines: ((1 to: 5000) collect: [ :i | i printString , ',b' ])).
	reader
		beStrict;
		skip: 2000.
	1000 timesRepeat: [
		self deny: reader atEnd.
		reader skip ].
	self assert: counting rowCalls equals: 0.
	self assert: reader next equals: #( '3001' 'b' ).
	self assert: reader recordNumber equals: 3001.
	reader skip: 1998.
	self assert: reader next equals: #( '5000' 'b' ).
	reader skip: 3.
	self assert: reader atEnd.
	self assert: reader recordNumber equals: 5000
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationBeforeEachRecord [
	"Few rows are built again, and a little is indexed again, after a change; nothing when the value is the same"

	| count text expected counting rows reader |
	count := self largeSize: 5000.
	text := self lines: ((1 to: count) collect: [ :i | i printString , ',' ]).
	counting := SimdCSVTestCountingBackend on: self backendObject.
	SimdCSVBackend testHook: #backend value: counting.
	reader := self reader: text.
	rows := OrderedCollection new.
	[ reader atEnd ] whileFalse: [
		rows add: (reader
				 emptyFieldValue: reader recordNumber printString;
				 next) ].
	expected := (1 to: count) asArray collect: [ :i |
		            {
			            i printString.
			            (i - 1) printString } ].
	self assert: rows asArray equals: expected.
	self assert: counting rowsBuilt <= (20 * count + 4096).
	counting := SimdCSVTestCountingBackend on: self backendObject.
	SimdCSVBackend testHook: #backend value: counting.
	reader := self reader: text.
	rows := OrderedCollection new.
	[ reader atEnd ] whileFalse: [
		rows add: (reader
				 separator: (reader recordNumber even
						  ifTrue: [ $; ]
						  ifFalse: [ $, ]);
				 next) ].
	self assert: rows asArray equals: ((1 to: count) asArray collect: [ :i |
			 i odd
				 ifTrue: [ { (i printString , ',') } ]
				 ifFalse: [
					 {
						 i printString.
						 nil } ] ]).
	self assert: counting units <= (4096 * count + (2 * text size)).
	self assert: counting rowsBuilt <= (20 * count + 4096).
	counting := SimdCSVTestCountingBackend on: self backendObject.
	SimdCSVBackend testHook: #backend value: counting.
	reader := self reader: text.
	[ reader atEnd ] whileFalse: [
		reader
			emptyFieldValue: nil;
			separator: $,;
			quote: $";
			fieldCount: nil;
			recordClass: Array;
			recordClassIsIndexable: true;
			ifInvalid: nil;
			next ].
	self assert: counting units equals: text size.
	self assert: counting rowsBuilt equals: count
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testMaxFieldsRaised [
	"A limit that was passed is raised: the record is read"

	self batchSizes do: [ :size |
		| reader |
		reader := self reader: 'a' , String lf , (String new: 2000 withAll: $,) , String lf , 'b'.
		reader
			batchBytes: size;
			maxFields: 1024.
		self assert: reader next equals: #( 'a' ).
		self assert: [ reader next ] signals: SimdCSVResourceError.
		reader maxFields: 1500.
		self assert: (self assert: [ reader next ] signals: SimdCSVResourceError) limit equals: 1500.
		reader maxFields: 4096.
		reader skipFailedRecord.
		self assert: reader next size equals: 2001.
		self assert: reader next equals: #( 'b' ).
		self assert: reader next isNil ]
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> numberedLines: count [
	"Lines of a number and a text: 1,v1 and so on"

	^ self lines: ((1 to: count) collect: [ :i | i printString , ',v' , i printString ])
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> partialReads [
	"Blocks that add the records left in a reader to a collection, by next, nextBatch and do:, so that the records read before an error that escapes are kept"

	^ {
		  [ :reader :out |
		  | record |
		  [ (record := reader next) notNil ] whileTrue: [ out add: record ] ].
		  [ :reader :out |
		  | batch |
		  [ (batch := reader nextBatch) notNil ] whileTrue: [
			  self deny: (batch includes: nil).
			  out addAll: batch ] ].
		  [ :reader :out | reader do: [ :record | out add: record ] ] }
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> reads [
	"Blocks that answer the records left in a reader: by next, nextBatch, do: and upToEnd"

	^ (self partialReads collect: [ :read |
		   [ :reader |
		   | out |
		   out := OrderedCollection new.
		   read value: reader value: out.
		   out asArray ] ]) , { [ :reader | reader upToEnd ] }
]

{ #category : 'helpers' }
SimdCSVDeliveryTest >> numbered: count changedAt: k [
	"The records of numberedLines: read by a converter of the first field and a second field, when a third field is added while the record numbered k is read"

	^ (1 to: count) collect: [ :i |
		  i <= k
			  ifTrue: [
				  {
					  i.
					  ('v' , i printString) } ]
			  ifFalse: [
				  {
					  i.
					  ('v' , i printString).
					  nil } ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationChangedByAConverter [
	"A converter that changes the configuration while a record is read: the change acts from the next record on. That record keeps the configuration it began with and is answered once: at the first record, in a batch, at the last record and at the first one of a batch (4096 rows; with batchBytes: 1, every record), at the end, by next, nextBatch, do: and upToEnd"

	| cases |
	cases := OrderedCollection new.
	self batchSizes do: [ :size | #( 1 3 10 ) do: [ :k | cases add: { 10. k. size } ] ].
	#( 4096 4097 ) do: [ :k | cases add: { 4200. k. 1048576 } ].
	cases do: [ :case |
		| count k expected |
		count := case first.
		k := case second.
		expected := self numbered: count changedAt: k.
		self reads do: [ :read |
			| reader changed |
			changed := false.
			reader := self reader: (self numberedLines: count).
			reader batchBytes: case third.
			reader
				addFieldConverter: [ :field |
					(changed not and: [ field = k printString ]) ifTrue: [
							changed := true.
							reader addField ].
					field asNumber ];
				addField.
			self assert: (read value: reader) equals: expected.
			self assert: reader recordNumber equals: count ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationChangedByEachRecord [
	"A converter changes the configuration at every record: each record has the configuration of the one before"

	| text expected |
	text := self lines: ((1 to: 40) collect: [ :i | i printString , ',' ]).
	expected := (1 to: 40) collect: [ :i |
		            {
			            i.
			            (i = 1 ifFalse: [ (i - 1) printString ]) } ].
	self batchSizes do: [ :size |
		self reads do: [ :read |
			| reader |
			reader := self reader: text.
			reader batchBytes: size.
			reader
				addFieldConverter: [ :field |
					reader emptyFieldValue: field.
					field asNumber ];
				addField.
			self assert: (read value: reader) equals: expected ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationChangedBeforeAnError [
	"A converter changes the configuration, then signals an error, at the record numbered k. Resumed, the record keeps the configuration it began with; retried, it is read again with the new one; passed by skipFailedRecord, it is not answered. Each record is answered once at most, by next, nextBatch, do: (and upToEnd when resumed)"

	#( 1 3 4096 ) do: [ :k |
		| count make |
		count := k + 7.
		"errors: how many times the converter of the record k signals"
		make := [ :errors :exception |
		        | reader changed left |
		        changed := false.
		        left := errors.
		        reader := self reader: (self numberedLines: count).
		        reader
			        addFieldConverter: [ :field |
				        field = k printString ifTrue: [
						        changed ifFalse: [
								        changed := true.
								        reader addField ].
						        left > 0 ifTrue: [
								        left := left - 1.
								        exception signal ] ].
				        field asNumber ];
			        addField.
		        reader ].
		"resumed: the record of the error has the configuration it began with"
		self reads do: [ :read |
			self
				assert: ([ read value: (make value: 1 value: Warning) ]
						 on: Warning
						 do: [ :warning | warning resume ])
				equals: (self numbered: count changedAt: k) ].
		self partialReads withIndexDo: [ :read :which |
			| reader out handled |
			"retried: the record of the error is read again, with the new configuration. nextBatch catches an error after the first record of a batch and reads that record again as it began: this converter signals once, so the handler sees it only at the first record of a batch, and the record keeps the old configuration otherwise"
			reader := make value: 1 value: ZeroDivide.
			out := OrderedCollection new.
			handled := false.
			[ read value: reader value: out ]
				on: ZeroDivide
				do: [ :error |
					handled := true.
					error retry ].
			which = 2 ifFalse: [ self assert: handled ].
			self assert: out asArray equals: (self numbered: count changedAt: (handled
						  ifTrue: [ k - 1 ]
						  ifFalse: [ k ])).
			"passed by skipFailedRecord in the handler: no record is answered twice, the one of the error never"
			reader := make value: SmallInteger maxVal value: ZeroDivide.
			out := OrderedCollection new.
			[ read value: reader value: out ]
				on: ZeroDivide
				do: [ :error |
					reader skipFailedRecord.
					error retry ].
			self assert: out asArray equals: ((self numbered: count changedAt: k) copyWithout: ((self numbered: count changedAt: k) at: k)) ].
		"a change after the error left the reader: the record of the error has it too (nextBatch would catch an error in a batch)"
		{ self partialReads first. self partialReads last } do: [ :read |
			| reader out |
			reader := make value: 1 value: ZeroDivide.
			out := OrderedCollection new.
			[ read value: reader value: out ]
				on: ZeroDivide
				do: [ :error | nil ].
			reader addField.
			read value: reader value: out.
			self assert: out asArray equals: (self numbered: k - 1 changedAt: k) , ((k to: count) collect: [ :i |
					  {
						  i.
						  ('v' , i printString).
						  nil.
						  nil } ]) ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testConfigurationChangedInTheHandler [
	"The handler of a conversion error changes the configuration: retried, the record is read again with it; resumed, the record has the value of the handler, once"

	#( 1 2 3 ) do: [ :k |
		| lines expected |
		lines := (1 to: 3) collect: [ :i | i printString ].
		lines at: k put: 'x'.
		expected := lines collect: [ :each | { (each = 'x' ifTrue: [ each ] ifFalse: [ each asNumber ]) } ].
		self partialReads do: [ :read |
			| reader out |
			reader := self reader: (self lines: lines).
			reader addIntegerField.
			out := OrderedCollection new.
			[ read value: reader value: out ]
				on: SimdCSVConversionError
				do: [ :error |
					reader ifInvalid: [ :text :record :field | text ].
					error retry ].
			self assert: out asArray equals: expected.
			reader := self reader: (self lines: lines).
			reader addIntegerField.
			out := OrderedCollection new.
			[ read value: reader value: out ]
				on: SimdCSVConversionError
				do: [ :error |
					reader ifInvalid: [ :text :record :field | text ].
					error resume: 7 ].
			self assert: out asArray equals: (expected collect: [ :each | each first = 'x' ifTrue: [ #( 7 ) ] ifFalse: [ each ] ]) ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testDialectChangedInTheHandler [
	"The handler of a conversion error fixes the dialect (separator:, dialect:, quote:) and retries: the record of the error is read again with it, none is lost, whatever the source and the size of the batches, by next, nextBatch and do:"

	| cases |
	cases := {
		         {
			         #( '1,10' '2;20' '3;30' ).
			         [ :reader | reader separator: $; ] }.
		         {
			         #( '1,10' '2;20' '3;30' ).
			         [ :reader | reader dialect: SimdCSVDialect semicolon ] }.
		         {
			         #( '1,10' '2,''20''' '3,''30''' ).
			         [ :reader | reader quote: $' ] } }.
	cases do: [ :case |
		self batchSizes do: [ :size |
			self partialReads do: [ :read |
				"a new source for each read: a stream is read once"
				self sourcesOf: (self lines: case first) do: [ :source :name |
					| reader out errors |
					reader := self reader: source.
					reader batchBytes: size.
					reader
						addIntegerField;
						addIntegerField.
					out := OrderedCollection new.
					errors := 0.
					[ read value: reader value: out ]
						on: SimdCSVConversionError
						do: [ :error |
							errors := errors + 1.
							(case second) value: reader.
							error retry ].
					self assert: errors equals: 1.
					self
						assert: out asArray = #( #( 1 10 ) #( 2 20 ) #( 3 30 ) )
						description: [ name , ' ' , size printString , ': ' , out asArray printString ].
					self assert: reader recordNumber equals: 3 ] ] ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testDialectChangedBeforeAnError [
	"A converter changes the separator, then a field of the same record cannot be converted: the error tells the record, line and position of that record as it was read; once the error has left, the record is read again with the new separator, and no record is lost or answered twice, by next, nextBatch and do:"

	#( 1 2 3 ) do: [ :k |
		| lines position expected |
		lines := (1 to: 4) collect: [ :i |
			         i < k
				         ifTrue: [ i printString , ',' , i printString , '0' ]
				         ifFalse: [
					         i = k
						         ifTrue: [ i printString , ',x' ]
						         ifFalse: [ i printString , ';' , i printString , '0' ] ] ].
		position := ((lines first: k - 1) inject: 1 into: [ :sum :each | sum + each size + 1 ]) + 2.
		expected := (1 to: 4) collect: [ :i |
			            i = k
				            ifTrue: [
					            {
						            (lines at: k).
						            nil } ]
				            ifFalse: [
					            {
						            i printString.
						            (i * 10) } ] ].
		self batchSizes do: [ :size |
			self partialReads do: [ :read |
				self sourcesOf: (self lines: lines) do: [ :source :name |
					| reader out errors |
					reader := self reader: source.
					reader batchBytes: size.
					reader
						addFieldConverter: [ :field |
							field = k printString ifTrue: [ reader separator: $; ].
							field ];
						addIntegerField.
					out := OrderedCollection new.
					errors := OrderedCollection new.
					[ read value: reader value: out ]
						on: SimdCSVConversionError
						do: [ :error | errors add: error ].
					self assert: errors size equals: 1.
					self assert: errors first record equals: k.
					self assert: errors first line equals: k.
					self assert: errors first position equals: position.
					read value: reader value: out.
					self
						assert: out asArray = expected
						description: [ name , ' ' , size printString , ': ' , out asArray printString ].
					self assert: reader recordNumber equals: 4 ] ] ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testBatchSignalsTheErrorOfARecordThatChangedTheConfiguration [
	"A converter of the second record sets ifInvalid:, then a field of that record cannot be converted: nextBatch signals the error as next does (the record keeps the configuration it began with), and once the error has left, the record is read again with the block"

	self batchSizes do: [ :size |
		self partialReads do: [ :read |
			| reader out errors |
			reader := self reader: (self lines: #( '1,10' '2,x' '3,30' )).
			reader batchBytes: size.
			reader
				addFieldConverter: [ :field |
					field = '2' ifTrue: [ reader ifInvalid: [ :text | -1 ] ].
					field asNumber ];
				addIntegerField.
			out := OrderedCollection new.
			errors := 0.
			[ read value: reader value: out ]
				on: SimdCSVConversionError
				do: [ :error | errors := errors + 1 ].
			self assert: errors equals: 1.
			read value: reader value: out.
			self assert: out asArray equals: #( #( 1 10 ) #( 2 -1 ) #( 3 30 ) ) ] ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testRecordNumberWhenAConverterPasses [
	"A converter that passes records (skip, a header) and changes the configuration: recordNumber counts what was read and passed, at the first record of a batch too"

	#( 1 3 ) do: [ :k |
		self batchSizes do: [ :size |
			#( #skipThenAdd #addThenSkip ) do: [ :how |
				| reader numbers changed |
				changed := false.
				reader := self reader: (self numberedLines: 6).
				reader batchBytes: size.
				reader
					addFieldConverter: [ :field |
						(changed not and: [ field = k printString ]) ifTrue: [
								changed := true.
								how == #skipThenAdd
									ifTrue: [
										reader
											skip;
											addField ]
									ifFalse: [
										reader
											addField;
											skip ] ].
						field asNumber ];
					addField.
				numbers := OrderedCollection new.
				[ reader next notNil ] whileTrue: [ numbers add: reader recordNumber ].
				self
					assert: numbers asArray = (1 to: 6) asArray
					description: [ how , ' at ' , k printString , ', ' , size printString , ': ' , numbers asArray printString ] ] ] ].
	"a header read by the converter of the record before it"
	self batchSizes do: [ :size |
		| reader numbers records |
		reader := self reader: (self lines: #( '1,v1' 'h1,h2' '3,v3' '4,v4' )).
		reader batchBytes: size.
		reader
			addFieldConverter: [ :field |
				field = '1' ifTrue: [ reader readHeader ].
				field ];
			addField.
		numbers := OrderedCollection new.
		records := OrderedCollection new.
		[ (reader next ifNotNil: [ :record | records add: record ]) notNil ] whileTrue: [ numbers add: reader recordNumber ].
		self assert: reader header equals: #( 'h1' 'h2' ).
		self assert: records asArray equals: #( #( '1' 'v1' ) #( '3' 'v3' ) #( '4' 'v4' ) ).
		self assert: numbers asArray equals: #( 2 3 4 ) ]
]

{ #category : 'tests' }
SimdCSVDeliveryTest >> testCloseLetsGoOfTheConfiguration [
	"A closed reader keeps nothing of a block of ifInvalid: or an empty value that were set aside before close, also when a converter closes it (and when an error then leaves that record, once close is sent again)"

	#( #outside #inConverter #escaped ) do: [ :where |
		| reader empty block |
		empty := Object new.
		block := [ :text | empty ].
		reader := self reader: (self lines: #( '1,,x' '2,,y' )).
		reader
			emptyFieldValue: empty;
			ifInvalid: block;
			addFieldConverter: [ :field |
				(where ~~ #outside and: [ field = '2' ]) ifTrue: [
						reader
							ifInvalid: nil;
							emptyFieldValue: nil;
							close.
						where == #escaped ifTrue: [ ZeroDivide signal ] ].
				field ];
			addField;
			addIntegerField.
		self assert: reader next equals: {
				'1'.
				empty.
				empty }.
		where == #outside
			ifTrue: [
				reader
					ifInvalid: nil;
					emptyFieldValue: nil;
					close ]
			ifFalse: [
				where == #inConverter
					ifTrue: [
						"the record being read keeps its configuration"
						self assert: reader next equals: {
								'2'.
								empty.
								empty } ]
					ifFalse: [
						self should: [ reader next ] raise: ZeroDivide.
						reader close ] ].
		self assert: reader isClosed.
		self assert: reader next isNil.
		#( #plannedEmpty #plannedInvalidBlock ) do: [ :name |
			self assert: (reader instVarNamed: name) isNil description: name ] ]
]
