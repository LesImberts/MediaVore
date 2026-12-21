// In-memory copies of `test/fixtures/` for `integration_test` on a device,
// where the host filesystem is unavailable. Verified against disk by
// `test/helpers/fixture_reader_test.dart`.
// ignore_for_file: lines_longer_than_80_chars

const Map<String, String> embeddedTextFixtures = {
  'openlibrary/search_dune_fr.json': r'''{
  "numFound": 4,
  "start": 0,
  "numFoundExact": true,
  "q": "dune",
  "docs": [
    {
      "key": "/works/OL893415W",
      "title": "Dune",
      "author_name": ["Frank Herbert"],
      "author_key": ["OL79034A"],
      "isbn": ["0441172717", "9780441172719"],
      "cover_i": 11481354,
      "first_publish_year": 1965,
      "subject": ["Science fiction"],
      "language": ["eng", "fre"],
      "editions": {
        "numFound": 120,
        "start": 0,
        "numFoundExact": true,
        "docs": [
          {
            "key": "/books/OL32000001M",
            "title": "Dune",
            "language": ["fre"],
            "cover_i": 12645114,
            "isbn": ["9782266320481"]
          }
        ]
      }
    },
    {
      "key": "/works/OL15000001W",
      "title": "Dune",
      "author_name": ["FRANK HERBERT"],
      "author_key": ["OL79034A"],
      "first_publish_year": 1964,
      "number_of_pages_median": 832,
      "language": ["fre"],
      "editions": {
        "numFound": 1,
        "start": 0,
        "numFoundExact": true,
        "docs": [
          {
            "key": "/books/OL32000002M",
            "title": "Dune",
            "language": ["fre"],
            "isbn": ["9782221101537"]
          }
        ]
      }
    },
    {
      "key": "/works/OL893512W",
      "title": "Dune Messiah",
      "author_name": ["Frank Herbert"],
      "author_key": ["OL79034A"],
      "cover_i": 2421405,
      "first_publish_year": 1969,
      "number_of_pages_median": 256,
      "language": ["eng", "fre"],
      "editions": {
        "numFound": 40,
        "start": 0,
        "numFoundExact": true,
        "docs": [
          {
            "key": "/books/OL32000003M",
            "title": "Le Messie de Dune",
            "language": ["fre"],
            "cover_i": 12645200
          }
        ]
      }
    },
    {
      "key": "/works/OL20000001W",
      "title": "Dune",
      "author_name": ["Someone Else"],
      "first_publish_year": 2001,
      "language": ["eng"],
      "editions": {
        "numFound": 1,
        "start": 0,
        "numFoundExact": true,
        "docs": [
          {
            "key": "/books/OL32000004M",
            "title": "Dune",
            "language": ["eng"]
          }
        ]
      }
    }
  ]
}
''',
  'tmdb/authentication.json':
      r'''{ "success": true, "status_code": 1, "status_message": "Success." }
''',
  'tmdb/collection.json': r'''{
  "id": 0,
  "name": "Collection",
  "overview": "Overview of the collection.",
  "poster_path": "/collection.jpg",
  "parts": [
    {
      "id": 0,
      "title": "Part",
      "original_title": "Part",
      "media_type": "movie",
      "overview": "Overview of the part.",
      "poster_path": "/part.jpg",
      "release_date": "2020-01-01",
      "genre_ids": [28],
      "vote_average": 7.0,
      "vote_count": 500
    }
  ]
}
''',
  'tmdb/credits.json': r'''{
  "cast": [
    { "id": 1, "name": "Actor 1", "character": "Role 1", "order": 0, "profile_path": "/a1.jpg" },
    { "id": 4, "name": "Actor 2", "character": "Role 2", "order": 1, "profile_path": null }
  ],
  "crew": [
    { "id": 2, "name": "Director 1", "job": "Director", "department": "Directing", "profile_path": null }
  ]
}
''',
  'tmdb/media_page.json': r'''{
  "page": 1,
  "results": [
    {
      "adult": false,
      "backdrop_path": "/b1.jpg",
      "genre_ids": [28, 12],
      "id": 101,
      "original_language": "en",
      "original_title": "Discover Movie 1",
      "overview": "First result.",
      "popularity": 90.0,
      "poster_path": "/d1.jpg",
      "release_date": "2021-03-01",
      "title": "Discover Movie 1",
      "vote_average": 7.9,
      "vote_count": 4200
    },
    {
      "adult": false,
      "backdrop_path": "/b2.jpg",
      "genre_ids": [35],
      "id": 102,
      "original_language": "fr",
      "original_title": "Discover Movie 2",
      "overview": "Second result.",
      "popularity": 80.0,
      "poster_path": "/d2.jpg",
      "release_date": "2019-07-12",
      "title": "Discover Movie 2",
      "vote_average": 7.1,
      "vote_count": 1300
    },
    {
      "adult": false,
      "backdrop_path": "/b3.jpg",
      "genre_ids": [18],
      "id": 103,
      "original_language": "en",
      "original_title": "Discover Movie 3",
      "overview": "Third result.",
      "popularity": 70.0,
      "poster_path": "/d3.jpg",
      "release_date": "2018-10-20",
      "title": "Discover Movie 3",
      "vote_average": 6.8,
      "vote_count": 900
    }
  ],
  "total_pages": 3,
  "total_results": 9
}
''',
  'tmdb/movie.json': r'''{
  "adult": false,
  "backdrop_path": "/backdrop.jpg",
  "belongs_to_collection": null,
  "genres": [
    { "id": 28, "name": "Action" },
    { "id": 878, "name": "Science Fiction" }
  ],
  "id": 0,
  "imdb_id": "tt0000000",
  "origin_country": ["US"],
  "original_language": "en",
  "original_title": "Movie",
  "overview": "Overview of the movie.",
  "popularity": 50.5,
  "poster_path": "/poster.jpg",
  "production_countries": [{ "iso_3166_1": "US", "name": "United States of America" }],
  "release_date": "2020-01-01",
  "runtime": 110,
  "status": "Released",
  "tagline": "A tagline.",
  "title": "Movie",
  "video": false,
  "vote_average": 7.5,
  "vote_count": 1000
}
''',
  'tmdb/person.json': r'''{
  "biography": "Biography of the person.",
  "birthday": "1970-01-01",
  "deathday": null,
  "gender": 2,
  "id": 0,
  "known_for_department": "Acting",
  "name": "Person",
  "place_of_birth": "Paris, France",
  "popularity": 30.0,
  "profile_path": "/person.jpg"
}
''',
  'tmdb/person_combined_credits.json': r'''{
  "cast": [
    {
      "id": 101,
      "media_type": "movie",
      "title": "Discover Movie 1",
      "character": "Role 1",
      "poster_path": "/d1.jpg",
      "release_date": "2021-03-01",
      "genre_ids": [28],
      "vote_average": 7.9,
      "vote_count": 4200
    }
  ],
  "crew": []
}
''',
  'tmdb/search_person.json': r'''{
  "page": 1,
  "results": [
    {
      "id": 1,
      "name": "Actor 1",
      "known_for_department": "Acting",
      "popularity": 30.0,
      "profile_path": "/a1.jpg",
      "known_for": []
    }
  ],
  "total_pages": 1,
  "total_results": 1
}
''',
  'tmdb/tv.json': r'''{
  "backdrop_path": "/backdrop.jpg",
  "created_by": [{ "id": 3, "name": "Creator 1", "profile_path": null }],
  "episode_run_time": [45],
  "first_air_date": "2020-01-01",
  "genres": [{ "id": 18, "name": "Drama" }],
  "id": 0,
  "in_production": false,
  "last_air_date": "2021-12-01",
  "last_episode_to_air": null,
  "name": "Show",
  "next_episode_to_air": null,
  "number_of_episodes": 0,
  "number_of_seasons": 0,
  "origin_country": ["US"],
  "original_language": "en",
  "original_name": "Show",
  "overview": "Overview of the show.",
  "popularity": 40.2,
  "poster_path": "/poster.jpg",
  "seasons": [],
  "status": "Ended",
  "type": "Scripted",
  "vote_average": 8.1,
  "vote_count": 800
}
''',
  'tmdb/tv_season.json': r'''{
  "_id": "season",
  "air_date": "2020-01-01",
  "id": 0,
  "name": "Season",
  "overview": "",
  "poster_path": "/season.jpg",
  "season_number": 0,
  "episodes": [
    {
      "air_date": "2020-01-01",
      "episode_number": 0,
      "id": 0,
      "name": "Episode",
      "overview": "Overview of the episode.",
      "runtime": 45,
      "season_number": 0,
      "still_path": "/still.jpg",
      "vote_average": 7.8
    }
  ]
}
''',
  'tmdb/videos.json': r'''{
  "results": [
    { "id": "v1", "iso_639_1": "en", "key": "abc123", "name": "Official Trailer", "site": "YouTube", "type": "Trailer", "official": true }
  ]
}
''',
  'tmdb/watch_providers.json': r'''{
  "results": {
    "FR": {
      "link": "https://www.themoviedb.org/movie/0/watch?locale=FR",
      "flatrate": [
        { "display_priority": 1, "logo_path": "/provider.jpg", "provider_id": 8, "provider_name": "Netflix" }
      ]
    },
    "US": {
      "link": "https://www.themoviedb.org/movie/0/watch?locale=US",
      "flatrate": [
        { "display_priority": 1, "logo_path": "/provider.jpg", "provider_id": 8, "provider_name": "Netflix" }
      ]
    }
  }
}
''',
  'trending_all_week.json': r'''{
  "page": 1,
  "results": [
    {
      "adult": false,
      "backdrop_path": "/a.jpg",
      "id": 1396,
      "name": "Breaking Bad",
      "original_name": "Breaking Bad",
      "overview": "A chemistry teacher turns to crime.",
      "poster_path": "/bb.jpg",
      "media_type": "tv",
      "original_language": "en",
      "genre_ids": [18, 80],
      "popularity": 410.2,
      "first_air_date": "2008-01-20",
      "vote_average": 8.9,
      "vote_count": 15000,
      "origin_country": ["US"]
    },
    {
      "adult": false,
      "backdrop_path": "/b.jpg",
      "id": 157336,
      "title": "Interstellar",
      "original_title": "Interstellar",
      "overview": "A team travels through a wormhole.",
      "poster_path": "/in.jpg",
      "media_type": "movie",
      "original_language": "en",
      "genre_ids": [12, 18, 878],
      "popularity": 380.1,
      "release_date": "2014-11-05",
      "video": false,
      "vote_average": 8.4,
      "vote_count": 36000
    },
    {
      "adult": false,
      "id": 6193,
      "name": "Leonardo DiCaprio",
      "original_name": "Leonardo DiCaprio",
      "media_type": "person",
      "popularity": 120.5,
      "gender": 2,
      "known_for_department": "Acting",
      "profile_path": "/ld.jpg"
    }
  ],
  "total_pages": 500,
  "total_results": 10000
}
''',
  'openlibrary/author_works.json': r'''{
  "size": 2,
  "entries": [
    {
      "key": "/works/OL893415W",
      "title": "Dune",
      "author_key": ["OL79034A"],
      "cover_i": 11481354,
      "first_publish_year": 1965,
      "subject": ["Science fiction"]
    },
    {
      "key": "/works/OL893512W",
      "title": "Dune Messiah",
      "author_key": ["OL79034A"],
      "first_publish_date": "1969",
      "number_of_pages_median": 256
    }
  ]
}
''',
  'openlibrary/subject_works.json': r'''{
  "name": "Science fiction",
  "work_count": 5,
  "works": [
    {
      "key": "/works/OL893415W",
      "title": "Dune",
      "authors": [
        {"key": "/authors/OL79034A", "name": "Frank Herbert"}
      ],
      "cover_id": 11481354,
      "first_publish_year": 1965,
      "number_of_pages_median": 412,
      "subject": ["Science fiction"]
    },
    {
      "key": "/works/OL9113816M",
      "title": "Foundation",
      "authors": [
        {"key": "/authors/OL34265A", "name": "Isaac Asimov"}
      ],
      "cover_id": 1234567,
      "first_publish_date": "August 1951",
      "number_of_pages": 255,
      "subjects": ["Science fiction"]
    },
    {
      "key": "/works/OL20000002W",
      "title": "Untitled Work",
      "authors": [
        {"key": "/authors/OL1000000A"}
      ]
    },
    {
      "key": "/works/OL20000004W",
      "title": "Array Author Book",
      "authors": [
        {"key": "OL7777777A", "name": "Structured Author"},
        {"key": "/authors/OL8888888A", "name": ""}
      ],
      "author_name": ["Flattened Author"]
    },
    {
      "key": "/works/OL20000003W",
      "title": "",
      "authors": [
        {"key": "/authors/OL1000000A"}
      ]
    }
  ]
}
''',
  'openlibrary/trending_weekly.json': r'''{
  "works": [
    {
      "key": "/works/OL25000001W",
      "title": "The Housemaid",
      "author_name": ["Freida McFadden"],
      "author_key": ["OL8500000A"],
      "cover_i": 14100000,
      "first_publish_year": 2022,
      "number_of_pages_median": 352,
      "subject": ["Thrillers (Fiction)"]
    },
    {
      "key": "/works/OL26000002W",
      "title": "Tomorrow, and Tomorrow, and Tomorrow",
      "author_name": ["Gabrielle Zevin"],
      "author_key": ["OL7300000A"],
      "first_publish_date": "July 2022",
      "number_of_pages": 401
    }
  ]
}
''',
  'google_books/invalid_key_400.json': r'''{
  "error": {
    "code": 400,
    "message": "API key not valid. Please pass a valid API key.",
    "errors": [
      {
        "message": "API key not valid. Please pass a valid API key.",
        "domain": "global",
        "reason": "badRequest"
      }
    ],
    "status": "INVALID_ARGUMENT",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "API_KEY_INVALID",
        "domain": "googleapis.com",
        "metadata": {
          "service": "books.googleapis.com"
        }
      },
      {
        "@type": "type.googleapis.com/google.rpc.LocalizedMessage",
        "locale": "en-US",
        "message": "API key not valid. Please pass a valid API key."
      }
    ]
  }
}
''',
  'google_books/service_blocked_403.json': r'''{
  "error": {
    "code": 403,
    "message": "Requests to this API books.googleapis.com method books.volumes.get are blocked.",
    "errors": [
      {
        "message": "Requests to this API books.googleapis.com method books.volumes.get are blocked.",
        "domain": "global",
        "reason": "forbidden"
      }
    ],
    "status": "PERMISSION_DENIED",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "API_KEY_SERVICE_BLOCKED",
        "domain": "googleapis.com",
        "metadata": {
          "service": "books.googleapis.com",
          "consumer": "projects/123456789"
        }
      }
    ]
  }
}
''',
  'google_books/service_disabled_403.json': r'''{
  "error": {
    "code": 403,
    "message": "Google Books API has not been used in project 123456789 before or it is disabled. Enable it by visiting https://console.developers.google.com/apis/api/books.googleapis.com/overview?project=123456789 then retry. If you enabled this API recently, wait a few minutes for the action to propagate to our systems and retry.",
    "errors": [
      {
        "message": "Google Books API has not been used in project 123456789 before or it is disabled. Enable it by visiting https://console.developers.google.com/apis/api/books.googleapis.com/overview?project=123456789 then retry. If you enabled this API recently, wait a few minutes for the action to propagate to our systems and retry.",
        "domain": "usageLimits",
        "reason": "accessNotConfigured"
      }
    ],
    "status": "PERMISSION_DENIED",
    "details": [
      {
        "@type": "type.googleapis.com/google.rpc.ErrorInfo",
        "reason": "SERVICE_DISABLED",
        "domain": "googleapis.com",
        "metadata": {
          "service": "books.googleapis.com",
          "consumer": "projects/123456789"
        }
      }
    ]
  }
}
''',
  'google_books/no_volumes.json': r'''{
  "kind": "books#volumes",
  "totalItems": 0
}
''',
  'google_books/quota_429.json': r'''{
  "error": {
    "code": 429,
    "message": "Quota exceeded for quota metric 'All requests' and limit 'All requests per day' of service 'books.googleapis.com' for consumer 'project_number:123456789'.",
    "errors": [
      {
        "message": "Quota exceeded for quota metric 'All requests'.",
        "domain": "global",
        "reason": "rateLimitExceeded"
      }
    ],
    "status": "RESOURCE_EXHAUSTED"
  }
}
''',
  'google_books/volume_found.json': r'''{
  "kind": "books#volumes",
  "totalItems": 1,
  "items": [
    {
      "id": "zyTCAlFPjgYC",
      "volumeInfo": {
        "title": "The Lord of the Rings",
        "authors": ["J.R.R. Tolkien"],
        "publisher": "Houghton Mifflin Harcourt",
        "publishedDate": "2005-07-15",
        "description": "One Ring to rule them all.",
        "readingModes": {"text": true, "image": true},
        "pageCount": 1178,
        "categories": ["Fiction", "Fantasy"],
        "language": "en",
        "imageLinks": {
          "smallThumbnail": "http://books.google.com/books/content?id=zyTCAlFPjgYC&printsec=frontcover&img=1&zoom=5",
          "thumbnail": "http://books.google.com/books/content?id=zyTCAlFPjgYC&printsec=frontcover&img=1&zoom=1"
        },
        "industryIdentifiers": [
          {"type": "ISBN_10", "identifier": "0618640150"},
          {"type": "ISBN_13", "identifier": "9780618640157"}
        ]
      }
    }
  ]
}
''',
  'video_links/vimeo_oembed.json': r'''{
  "type": "video",
  "version": "1.0",
  "provider_name": "Vimeo",
  "provider_url": "https://vimeo.com/",
  "title": "The New Vimeo Player",
  "author_name": "Vimeo Staff",
  "author_url": "https://vimeo.com/staff",
  "is_plus": "0",
  "account_type": "staff",
  "html": "<iframe src=\"https://player.vimeo.com/video/76979871\" width=\"480\" height=\"270\" frameborder=\"0\"></iframe>",
  "width": 480,
  "height": 270,
  "duration": 95,
  "description": "This is a video about the brand new player.",
  "thumbnail_url": "https://i.vimeocdn.com/video/511693042_295x166.webp",
  "thumbnail_width": 295,
  "thumbnail_height": 166,
  "thumbnail_url_with_play_button": "https://i.vimeocdn.com/filter/overlay?src0=https%3A%2F%2Fi.vimeocdn.com%2Fvideo%2F511693042_295x166.webp&src1=https%3A%2F%2Ff.vimeocdn.com%2Fimages%2Fv6%2Fplay.png",
  "upload_date": "2015-04-12 09:14:11",
  "video_id": 76979871,
  "uri": "/videos/76979871"
}
''',
  'video_links/youtube_oembed.json': r'''{
  "title": "Rick Astley - Never Gonna Give You Up (Official Music Video)",
  "author_name": "Rick Astley",
  "author_url": "https://www.youtube.com/@RickAstleyYT",
  "type": "video",
  "height": 113,
  "width": 200,
  "version": "1.0",
  "provider_name": "YouTube",
  "provider_url": "https://www.youtube.com/",
  "thumbnail_height": 360,
  "thumbnail_width": 480,
  "thumbnail_url": "https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg",
  "html": "<iframe width=\"480\" height=\"270\" src=\"https://www.youtube.com/embed/dQw4w9WgXcQ\" frameborder=\"0\" allowfullscreen></iframe>"
}
''',
  'video_links/dailymotion.json': r'''{
  "id": "x378hbb",
  "title": "The Dailymotion Video",
  "description": "A video hosted on Dailymotion with a description.",
  "thumbnail_720_url": "https://s2.dmcdn.net/v/CUkP21/x720",
  "owner.screenname": "Dailymotion Creator",
  "duration": 213,
  "created_time": 1577836800
}
''',
  'wikidata/adaptations_fwd.json': r'''{
  "head" : {
    "vars" : [ "film", "filmLabel", "movieId", "tvId" ]
  },
  "results" : {
    "bindings" : [ {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q18011127"
      },
      "filmLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune"
      }
    }, {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q987305"
      },
      "filmLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Frank Herbert's Dune"
      },
      "tvId" : {
        "type" : "literal",
        "value" : "19566"
      }
    }, {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q114819"
      },
      "filmLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune"
      },
      "movieId" : {
        "type" : "literal",
        "value" : "841"
      }
    }, {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q60834962"
      },
      "filmLabel" : {
        "xml:lang" : "mul",
        "type" : "literal",
        "value" : "Dune"
      },
      "movieId" : {
        "type" : "literal",
        "value" : "438631"
      }
    }, {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q137321823"
      },
      "filmLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune: Adventures in the Imperium"
      }
    }, {
      "film" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q109228991"
      },
      "filmLabel" : {
        "xml:lang" : "mul",
        "type" : "literal",
        "value" : "Dune: Part Two"
      },
      "movieId" : {
        "type" : "literal",
        "value" : "693134"
      }
    } ]
  }
}''',
  'wikidata/adaptations_rev.json': r'''{
  "head" : {
    "vars" : [ "book", "bookLabel", "olKey" ]
  },
  "results" : {
    "bindings" : [ {
      "book" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q190192"
      },
      "olKey" : {
        "type" : "literal",
        "value" : "OL893415W"
      },
      "bookLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune"
      }
    }, {
      "book" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q190192"
      },
      "olKey" : {
        "type" : "literal",
        "value" : "OL893527W"
      },
      "bookLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune"
      }
    }, {
      "book" : {
        "type" : "uri",
        "value" : "http://www.wikidata.org/entity/Q190192"
      },
      "olKey" : {
        "type" : "literal",
        "value" : "OL893461W"
      },
      "bookLabel" : {
        "xml:lang" : "en",
        "type" : "literal",
        "value" : "Dune"
      }
    } ]
  }
}''',
};

const Map<String, String> embeddedBinaryFixturesBase64 = {
  'export_v1.4.4.mdv':
      'UEsDBBQAAAgIAHuFeF1a7IYsOAAAADYAAAAIAAAAbWV0YS5jc3YrSy0qzszP00mtKMgvKklNcSzRKc4vLUpO5eUy1DEyMDLTNTTUNTIKMbC0MjCwMjDQMzAwiNIBAFBLAwQUAAAICAB7hXhd6OSBXsMAAAB7AQAACAAAAHNlZW4uY3N2jc7NSgNBEATgeyDvsA9Qm3SPGRNyE4LgQRGyJ2+T3SYZcX6Y6UQEH142iARPC03RdfkoDcPhaYB+ZYF6/RDkVFXKq9MTqkjcORVUcTXFl3M4SIFkX9Mgv62co/ogOEosUuczawkhXbzgecxm7MtsLS3e8xGGzKolbpk6Q1sab0FEbwCYCQ+9+hS/972X2Evz6K99GnrfEne82d5NRZkIesH+lD6b8V9mptuV6yu4vl3JYKwsdsUFN59NAEzH/wDzB/wAUEsDBBQAAAgIAHuFeF3EYhVKJQAAACYAAAAJAAAAbGlrZXMuY3N2K8lNSfJM0SmpLEjVKcksyUnl5TI1NdDJzS/LTNXxBZEKpqYGAFBLAwQUAAAICAB7hXhd6cFPNXcAAACMAAAAEQAAAG5vdGlmaWNhdGlvbnMuY3N2LccxCsJAEEbhXvAOHmAS/93S2sYmCFrZTcjErGycZWei5PaiCK/4ns9DfxrI1yLkybNQUXOpZ/aJqmRhkyO7kAmbPrtl7qWSlGQ6yP94ce3U07huNxEgf9Fl0vfu632JQPsod4qIaBAahCtw+NUCuFGgQCNnkw9QSwMEFAAACAgAe4V4XeFJ6lBgAAAAfgAAAAkAAABsaXN0cy5jc3ZdiTEKgDAQBHvBP/iALaKSR1hoY2Gt5sDDxAhZFH8v6cRmmGG8Jg5zEDC4pXPgcwqo9IIzJqXGoyzumevmNRHWNgjxUkGfWeU2ZTGJ7HI4WNv+dvvdtTHghXGLd5W9fgFQSwMEFAAACAgAe4V4XfPx9KN/AAAAmwAAAAwAAABxdWlja2FkZC5jc3Y9jMEKwjAQBe+C/+AHbOrbKBR6E7x4KYI9eUvJYiO2CclW8e+lIh5nBkZH35886TsJFXElTu089pJJUijRy4/CVCSr+IOSC/noVEiDPoRSLCr57HRYrxggfRLTjizs3qA2sB3XDdAAFYDrEmDABtx97T9chvjaLIdtYqC6p9sHUEsBAhQAFAAACAgAe4V4XVrshiw4AAAANgAAAAgAAAAAAAAAAAAAAKQBAAAAAG1ldGEuY3N2UEsBAhQAFAAACAgAe4V4XejkgV7DAAAAewEAAAgAAAAAAAAAAAAAAKQBXgAAAHNlZW4uY3N2UEsBAhQAFAAACAgAe4V4XcRiFUolAAAAJgAAAAkAAAAAAAAAAAAAAKQBRwEAAGxpa2VzLmNzdlBLAQIUABQAAAgIAHuFeF3pwU81dwAAAIwAAAARAAAAAAAAAAAAAACkAZMBAABub3RpZmljYXRpb25zLmNzdlBLAQIUABQAAAgIAHuFeF3hSepQYAAAAH4AAAAJAAAAAAAAAAAAAACkATkCAABsaXN0cy5jc3ZQSwECFAAUAAAICAB7hXhd8/H0o38AAACbAAAADAAAAAAAAAAAAAAApAHAAgAAcXVpY2thZGQuY3N2UEsFBgAAAAAGAAYAUwEAAGkDAAAAAA==',
};
