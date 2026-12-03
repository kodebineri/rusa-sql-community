import '../models/sql_models.dart';
import '../utils/sql_ddl.dart';
import '../utils/sql_query.dart';
import '../utils/sql_result_limit.dart';
import 'database_engine.dart';

/// Bundled offline SQL data.
///
/// The two sample datasets mirror `sample_library.json` and
/// `sample_social_network.json` in the repository root. They are exposed as
/// SQL databases with a `public` schema, primary-keyed by `id`, so the whole
/// UI can be explored without a server.
class SampleSqlEngine extends SqlEngineBase {
  static final SampleSqlEngine instance = SampleSqlEngine.seeded();

  SampleSqlEngine();

  factory SampleSqlEngine.seeded() => SampleSqlEngine()..seedSampleData();

  @override
  bool get isLocal => true;

  @override
  String get connectionLabel => 'Sample Data';

  @override
  String? get activeDatabase => null;

  void seedSampleData() {
    final books = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a001',
        'title': 'The Silent Horizon',
        'author': 'Elena Rostova',
        'isbn': '978-3-16-148410-0',
        'published_year': 2019,
        'publisher_id': '60c72b2f9b1d8b0015f8a010',
        'genre_ids': ['60c72b2f9b1d8b0015f8a020', '60c72b2f9b1d8b0015f8a021'],
        'copies_available': 4,
        'rating': 4.5,
      },
      {
        'id': '60c72b2f9b1d8b0015f8a002',
        'title': 'Algorithms of the Mind',
        'author': 'Dr. Marcus Vance',
        'isbn': '978-1-23-456789-7',
        'published_year': 2022,
        'publisher_id': '60c72b2f9b1d8b0015f8a011',
        'genre_ids': ['60c72b2f9b1d8b0015f8a022'],
        'copies_available': 2,
        'rating': 4.8,
      },
    ];
    final publishers = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a010',
        'name': 'Apex Academic Press',
        'city': 'Boston',
        'country': 'USA',
        'founded_year': 1985,
      },
      {
        'id': '60c72b2f9b1d8b0015f8a011',
        'name': 'Vanguard Publishing House',
        'city': 'London',
        'country': 'UK',
        'founded_year': 2001,
      },
    ];
    final genres = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a020',
        'name': 'Science Fiction',
        'description':
            'Speculative fiction dealing with imaginative and futuristic concepts.',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a021',
        'name': 'Mystery',
        'description':
            'Fiction revolving around the solution of a crime or secrets.',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a022',
        'name': 'Technology',
        'description':
            'Non-fiction works discussing computing, artificial intelligence, and software.',
      },
    ];
    final users = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a030',
        'username': 'coder_sam',
        'email': 'samuel.dev@example.com',
        'profile': {
          'display_name': 'Sam Thorne',
          'bio': 'Building scalable systems and drinking espresso.',
          'location': 'Seattle, WA',
        },
        'followers_count': 342,
        'created_at': '2023-01-15T08:30:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a031',
        'username': 'design_maya',
        'email': 'maya.art@example.com',
        'profile': {
          'display_name': 'Maya Lin',
          'bio': 'UI/UX enthusiast and digital illustrator.',
          'location': 'Toronto, Canada',
        },
        'followers_count': 1280,
        'created_at': '2023-03-22T14:15:00.000Z',
      },
    ];
    final posts = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a040',
        'author_id': '60c72b2f9b1d8b0015f8a030',
        'content': 'Just ran my first SQL join and loving the flexibility.',
        'tags': ['sql', 'database', 'backend'],
        'likes_count': 42,
        'created_at': '2023-10-01T10:00:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a041',
        'author_id': '60c72b2f9b1d8b0015f8a031',
        'content':
            "Minimalist design isn't about removing features—it's about removing friction.",
        'tags': ['design', 'ux', 'product'],
        'likes_count': 115,
        'created_at': '2023-10-02T16:45:00.000Z',
      },
    ];
    final comments = <Map<String, dynamic>>[
      {
        'id': '60c72b2f9b1d8b0015f8a050',
        'post_id': '60c72b2f9b1d8b0015f8a040',
        'author_id': '60c72b2f9b1d8b0015f8a031',
        'text':
            'Congrats Sam! Joins are a game changer once you get indexing right.',
        'created_at': '2023-10-01T10:15:00.000Z',
      },
      {
        'id': '60c72b2f9b1d8b0015f8a051',
        'post_id': '60c72b2f9b1d8b0015f8a041',
        'author_id': '60c72b2f9b1d8b0015f8a030',
        'text': '100% agree. Simple interfaces hide complex engineering.',
        'created_at': '2023-10-02T17:05:00.000Z',
      },
    ];

    String hexId(int n) => n.toRadixString(16).padLeft(3, '0');
    String seedId(String prefix, int n) => '${prefix}${hexId(n)}';

    const publisherCities = <(String, String, String, int)>[
      ('Apex Academic Press', 'Boston', 'USA', 1985),
      ('Vanguard Publishing House', 'London', 'UK', 2001),
      ('Northwind Books', 'Seattle', 'USA', 1994),
      ('Blue River Press', 'Portland', 'USA', 2008),
      ('Silver Oak Publishing', 'Austin', 'USA', 2012),
      ('Maple Leaf Editions', 'Toronto', 'Canada', 1999),
      ('Harborlight Media', 'Sydney', 'Australia', 2005),
      ('Cedar & Stone', 'Denver', 'USA', 2010),
      ('Redwood Academic', 'San Francisco', 'USA', 1991),
      ('Iron Gate Press', 'Chicago', 'USA', 1988),
      ('Saffron House', 'Mumbai', 'India', 2003),
      ('Lighthouse Books', 'Dublin', 'Ireland', 1997),
      ('Summit Publishing', 'Zurich', 'Switzerland', 2006),
      ('Orchid Lane Press', 'Singapore', 'Singapore', 2011),
      ('Copper Canyon Media', 'Phoenix', 'USA', 2014),
      ('Evergreen Editions', 'Vancouver', 'Canada', 2000),
      ('Granite Peak Press', 'Edinburgh', 'UK', 1993),
      ('Sunrise Academic', 'Tokyo', 'Japan', 2007),
      ('Mosaic Books', 'Berlin', 'Germany', 1996),
      ('Riverbend Publishing', 'Nashville', 'USA', 2013),
      ('Open Plain Press', 'Amsterdam', 'Netherlands', 2004),
      ('Cloud Nine Media', 'Auckland', 'New Zealand', 2015),
      ('Paper Trail Books', 'Melbourne', 'Australia', 2009),
      ('Golden Quill', 'Cape Town', 'South Africa', 2002),
      ('Stonebridge Press', 'Oslo', 'Norway', 1998),
      ('Bright Harbor', 'Lisbon', 'Portugal', 2016),
      ('Elm Street Publishing', 'Boston', 'USA', 1990),
      ('Fjord Editions', 'Stockholm', 'Sweden', 2001),
      ('Prairie House', 'Calgary', 'Canada', 2017),
      ('Delta Press', 'New Orleans', 'USA', 1995),
      ('Crescent Moon Books', 'Istanbul', 'Turkey', 2008),
      ('Banyan Tree Publishing', 'Bangalore', 'India', 2010),
      ('Polar Star Media', 'Helsinki', 'Finland', 2003),
      ('Oakwood Academic', 'Oxford', 'UK', 1987),
      ('Sierra Vista Press', 'Madrid', 'Spain', 2012),
      ('Coral Reef Books', 'Miami', 'USA', 2018),
      ('Windmill Editions', 'Rotterdam', 'Netherlands', 1999),
      ('Highland Press', 'Glasgow', 'UK', 2006),
      ('Desert Bloom Publishing', 'Dubai', 'UAE', 2014),
      ('Willow Creek Books', 'Portland', 'USA', 2011),
      ('Mariner House', 'Halifax', 'Canada', 2004),
      ('Amber Road Press', 'Prague', 'Czech Republic', 2009),
      ('Snowcap Publishing', 'Reykjavik', 'Iceland', 2015),
      ('Indigo Ink', 'Seoul', 'South Korea', 2007),
      ('Terracotta Books', 'Rome', 'Italy', 1992),
      ('Juniper Press', 'Boulder', 'USA', 2013),
      ('Seabreeze Editions', 'Auckland', 'New Zealand', 2016),
      ('Compass Point Publishing', 'San Diego', 'USA', 2005),
    ];
    for (var i = publishers.length; i < 50; i++) {
      final meta = publisherCities[i % publisherCities.length];
      publishers.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f8c', i),
        'name': i < publisherCities.length
            ? meta.$1
            : '${meta.$1} ${i - publisherCities.length + 2}',
        'city': meta.$2,
        'country': meta.$3,
        'founded_year': meta.$4 + (i ~/ publisherCities.length),
      });
    }

    const genreSeeds = <(String, String)>[
      ('Science Fiction', 'Speculative fiction dealing with imaginative and futuristic concepts.'),
      ('Mystery', 'Fiction revolving around the solution of a crime or secrets.'),
      ('Technology', 'Non-fiction works discussing computing, artificial intelligence, and software.'),
      ('History', 'Accounts and analysis of past events and civilizations.'),
      ('Biography', 'Life stories of notable people and their impact.'),
      ('Fantasy', 'Fiction with magical elements and imagined worlds.'),
      ('Philosophy', 'Works exploring fundamental questions about existence and knowledge.'),
      ('Psychology', 'Studies of mind, behavior, and human experience.'),
      ('Business', 'Books about management, strategy, and entrepreneurship.'),
      ('Science', 'Non-fiction covering natural and physical sciences.'),
      ('Poetry', 'Literary work expressing ideas through rhythm and style.'),
      ('Travel', 'Guides and narratives about places and journeys.'),
      ('Health', 'Books on wellness, medicine, and healthy living.'),
      ('Education', 'Works about teaching, learning, and pedagogy.'),
      ('Art', 'Books exploring visual arts, design, and creativity.'),
      ('Cooking', 'Recipes, techniques, and food culture.'),
      ('Politics', 'Analysis of governance, policy, and civic life.'),
      ('Economics', 'Works on markets, trade, and economic systems.'),
      ('Mathematics', 'Books covering mathematical concepts and applications.'),
      ('Engineering', 'Practical and theoretical works on engineering disciplines.'),
      ('Law', 'Books about legal systems, rights, and regulation.'),
      ('Religion', 'Works on faith, spirituality, and religious traditions.'),
      ('Sports', 'Books about athletic competition and fitness.'),
      ('Music', 'Works on musical theory, history, and performance.'),
      ('Drama', 'Plays and works written for theatrical performance.'),
      ('Romance', 'Fiction focused on relationships and emotional journeys.'),
      ('Thriller', 'Suspenseful fiction with tension and high stakes.'),
      ('Horror', 'Fiction intended to evoke fear or unease.'),
      ('Adventure', 'Fiction centered on exciting journeys and challenges.'),
      ('Humor', 'Works intended to entertain and amuse.'),
      ('Self-Help', 'Books offering personal development guidance.'),
      ('Reference', 'Informational works for quick lookup and facts.'),
      ('Comics', 'Illustrated sequential art and graphic storytelling.'),
      ('Young Adult', 'Fiction written for adolescent readers.'),
      ('Children', 'Books created for young readers.'),
      ('Classics', 'Enduring works of recognized literary merit.'),
      ('Short Stories', 'Collections of brief fictional narratives.'),
      ('Essays', 'Short nonfiction works expressing an author’s perspective.'),
      ('Journalism', 'Reported nonfiction about current events and issues.'),
      ('Anthropology', 'Studies of human societies and cultures.'),
      ('Sociology', 'Works examining social behavior and institutions.'),
      ('Environment', 'Books about nature, ecology, and sustainability.'),
      ('Gardening', 'Guides to growing and caring for plants.'),
      ('Photography', 'Works on photographic technique and visual storytelling.'),
      ('Architecture', 'Books about building design and the built environment.'),
      ('Film', 'Works on cinema history, theory, and production.'),
      ('Gaming', 'Books about games, game design, and play culture.'),
      ('True Crime', 'Non-fiction accounts of real crimes and investigations.'),
      ('Memoir', 'Personal accounts drawn from the author’s life.'),
      ('Parenting', 'Books about raising and supporting children.'),
    ];
    for (var i = genres.length; i < 50; i++) {
      final seed = genreSeeds[i % genreSeeds.length];
      genres.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f8d', i),
        'name': i < genreSeeds.length ? seed.$1 : '${seed.$1} ${i - genreSeeds.length + 2}',
        'description': seed.$2,
      });
    }

    const bookSeeds = <(String, String, int, double, int)>[
      ('The Silent Horizon', 'Elena Rostova', 2019, 4.5, 4),
      ('Algorithms of the Mind', 'Dr. Marcus Vance', 2022, 4.8, 2),
      ('The Last Cartographer', 'Hannah Cole', 2018, 4.2, 6),
      ('Beneath the Iron Sky', 'Julian Park', 2016, 4.1, 3),
      ('Practical Data Thinking', 'Nora Patel', 2020, 4.6, 5),
      ('Echoes of the Archive', 'Miriam Stone', 2014, 4.0, 2),
      ('The Glass Meridian', 'Owen Hart', 2011, 3.9, 4),
      ('Networks and Neurons', 'Dr. Lina Zhou', 2020, 4.7, 3),
      ('A Quiet Grammar of Cities', 'Samuel Reed', 2009, 4.3, 1),
      ('The Seventh Lantern', 'Priya Nandakumar', 2017, 4.4, 5),
      ('Code and Consequence', 'Ibrahim Diallo', 2020, 4.5, 7),
      ('The Orchard Keeper’s Almanac', 'Tessa Bloom', 2005, 3.8, 2),
      ('Signals in the Dust', 'Rafael Mendes', 2013, 4.1, 4),
      ('The Long Computation', 'Ada Whitfield', 2001, 4.0, 3),
      ('Margin Notes on Reality', 'Victor Hale', 2008, 3.7, 2),
      ('The Amber Observatory', 'Claire Fontaine', 2015, 4.2, 6),
      ('Systems of Small Things', 'Kenji Mori', 2019, 4.6, 5),
      ('The Paper Kingdom', 'Lucia Ferrer', 2003, 3.9, 2),
      ('Before the First Query', 'Harold Finch', 1998, 4.1, 1),
      ('The River Between Tables', 'Anika Bose', 2012, 4.3, 4),
      ('Fault Lines and Footnotes', 'Graham Pierce', 2007, 3.8, 3),
      ('The Cobalt Archive', 'Sofia Marin', 2016, 4.4, 5),
      ('Learning in Loops', 'Darius Kim', 2020, 4.5, 8),
      ('The Clockmaker’s Paradox', 'Evelyn Shaw', 2000, 4.0, 2),
      ('Maps of Unseen Rooms', 'Noah Bennett', 2018, 4.2, 3),
      ('The Practical Philosopher', 'Helena Voss', 2006, 3.9, 2),
      ('Index of Forgotten Stars', 'Mateo Cruz', 2014, 4.1, 4),
      ('Small Bets, Big Systems', 'Rina Kapoor', 2020, 4.7, 6),
      ('The Winter Schema', 'Lars Ekberg', 2010, 3.8, 1),
      ('Letters from the Edge Node', 'June Park', 2017, 4.3, 3),
      ('The Stone and the Signal', 'Peter Okafor', 2004, 4.0, 2),
      ('Designing for Quiet', 'Maya Ellison', 2019, 4.6, 5),
      ('The Ninth Migration', 'Isabel Rocha', 2011, 4.1, 4),
      ('A Field Guide to Errors', 'Tomás Rivera', 2013, 3.9, 3),
      ('The Infinite Ledger', 'Beatrice Holt', 1999, 4.2, 2),
      ('Threads of the Old Network', 'Yusuf Demir', 2008, 4.0, 3),
      ('The Calm Refactor', 'Sienna Brooks', 2020, 4.8, 7),
      ('Under the Cedar Index', 'Arthur Lane', 2002, 3.7, 2),
      ('The Geometry of Rain', 'Naomi Sato', 2015, 4.4, 4),
      ('Notes from a Reliable System', 'Omar Haddad', 2018, 4.5, 5),
      ('The Last Reliable Narrator', 'Faye Morgan', 2009, 4.1, 3),
      ('Chasing the Blue Commit', 'Leo Martins', 2016, 4.0, 2),
      ('The Quiet Path Through Data', 'Asha Verma', 2020, 4.6, 6),
      ('An Atlas of Small Failures', 'Rowan Blake', 2007, 3.8, 2),
      ('The Harbor of Second Chances', 'Elise Moreau', 2012, 4.3, 4),
      ('A Manual for Curious Minds', 'Daniel Cho', 2019, 4.5, 5),
      ('The Distant Normal Form', 'Greta Lind', 2001, 3.9, 1),
      ('Beyond the Final Migration', 'Caleb Morris', 2014, 4.2, 3),
    ];
    for (var i = books.length; i < 50; i++) {
      final seed = bookSeeds[i % bookSeeds.length];
      final publisher = publishers[i % publishers.length]['id'] as String;
      final genreA = genres[i % genres.length]['id'] as String;
      final genreB = genres[(i + 7) % genres.length]['id'] as String;
      final author = seed.$2.contains('Vance') ? 'Dr. Marcus Vale' : seed.$2;
      books.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f8e', i),
        'title': i < bookSeeds.length ? seed.$1 : '${seed.$1} (${i - bookSeeds.length + 2})',
        'author': author,
        'isbn': '978-1-${(100000000 + i * 7919).toString().padLeft(9, '0')}-${i % 10}',
        'published_year': seed.$3 <= 2020 ? seed.$3 : 2020,
        'publisher_id': publisher,
        'genre_ids': i.isEven ? <String>[genreA, genreB] : <String>[genreA],
        'copies_available': seed.$5,
        'rating': seed.$4,
      });
    }

    const firstNames = <String>[
      'Sam', 'Maya', 'Alex', 'Jordan', 'Taylor', 'Riley', 'Casey', 'Morgan', 'Avery', 'Quinn',
      'Harper', 'Rowan', 'Skyler', 'Reese', 'Parker', 'Dakota', 'Emerson', 'Finley', 'Hayden', 'Jamie',
      'Kai', 'Logan', 'Noah', 'Elliot', 'Charlie', 'Sage', 'River', 'Phoenix', 'Robin', 'Shawn',
      'Cameron', 'Drew', 'Frankie', 'Jules', 'Kendall', 'Lee', 'Micah', 'Nico', 'Oakley', 'Peyton',
      'Remy', 'Sawyer', 'Tatum', 'Uma', 'Val', 'Wren', 'Xen', 'Yael', 'Zane', 'Ari',
    ];
    const lastNames = <String>[
      'Thorne', 'Lin', 'Kim', 'Patel', 'Garcia', 'Nguyen', 'Brown', 'Singh', 'Martinez', 'Davis',
      'Wilson', 'Anderson', 'Clark', 'Lewis', 'Walker', 'Hall', 'Young', 'King', 'Wright', 'Lopez',
      'Hill', 'Scott', 'Green', 'Adams', 'Baker', 'Nelson', 'Carter', 'Mitchell', 'Perez', 'Roberts',
      'Turner', 'Phillips', 'Campbell', 'Parker', 'Evans', 'Edwards', 'Collins', 'Stewart', 'Morris', 'Rogers',
      'Reed', 'Cook', 'Morgan', 'Bell', 'Murphy', 'Bailey', 'Rivera', 'Cooper', 'Richardson', 'Cox',
    ];
    const cities = <String>[
      'Seattle, WA', 'Toronto, Canada', 'Berlin, Germany', 'Austin, TX', 'London, UK',
      'Dublin, Ireland', 'Sydney, Australia', 'Tokyo, Japan', 'Nairobi, Kenya', 'Lima, Peru',
    ];
    for (var i = users.length; i < 50; i++) {
      final first = firstNames[i % firstNames.length];
      final last = lastNames[i % lastNames.length];
      final handle = '${first.toLowerCase()}_${last.toLowerCase()}$i';
      users.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f8f', i),
        'username': handle,
        'email': '$handle@example.com',
        'profile': <String, dynamic>{
          'display_name': '$first $last',
          'bio': 'Sample profile bio for $first $last.',
          'location': cities[i % cities.length],
        },
        'followers_count': 20 + i * 17,
        'created_at': '2024-01-${((i % 28) + 1).toString().padLeft(2, '0')}T${(8 + (i % 12)).toString().padLeft(2, '0')}:00:00.000Z',
      });
    }

    const postTags = <List<String>>[
      ['sql', 'database', 'backend'],
      ['design', 'ux', 'product'],
      ['flutter', 'ui', 'mobile'],
      ['testing', 'quality', 'ci'],
      ['postgres', 'indexes', 'performance'],
      ['mysql', 'migrations', 'ops'],
      ['api', 'rest', 'backend'],
      ['security', 'auth', 'backend'],
      ['docs', 'writing', 'product'],
      ['data', 'analytics', 'sql'],
    ];
    for (var i = posts.length; i < 50; i++) {
      final author = users[i % users.length]['id'] as String;
      posts.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f90', i),
        'author_id': author,
        'content': 'Sample post #$i about building reliable data tools.',
        'tags': postTags[i % postTags.length],
        'likes_count': 5 + i * 3,
        'created_at': '2024-02-${((i % 28) + 1).toString().padLeft(2, '0')}T${(9 + (i % 10)).toString().padLeft(2, '0')}:30:00.000Z',
      });
    }

    for (var i = comments.length; i < 50; i++) {
      final post = posts[i % posts.length]['id'] as String;
      final author = users[(i + 3) % users.length]['id'] as String;
      comments.add(<String, dynamic>{
        'id': seedId('60c72b2f9b1d8b0015f91', i),
        'post_id': post,
        'author_id': author,
        'text': 'Sample comment #$i: this is helpful context.',
        'created_at': '2024-03-${((i % 28) + 1).toString().padLeft(2, '0')}T${(10 + (i % 10)).toString().padLeft(2, '0')}:15:00.000Z',
      });
    }

    final library = SqlSchema('public');
    library.tables['books'] = _table(
      'books',
      'public',
      books,
      indexes: [
        const SqlIndex(
          name: 'books_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'books_isbn_key', columns: ['isbn'], unique: true),
        const SqlIndex(
          name: 'books_publisher_id_idx',
          columns: ['publisher_id'],
        ),
      ],
    );
    library.tables['publishers'] = _table(
      'publishers',
      'public',
      publishers,
      indexes: [
        const SqlIndex(
          name: 'publishers_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'publishers_name_idx', columns: ['name']),
      ],
    );
    library.tables['genres'] = _table(
      'genres',
      'public',
      genres,
      indexes: [
        const SqlIndex(
          name: 'genres_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'genres_name_idx', columns: ['name']),
      ],
    );

    final social = SqlSchema('public');
    social.tables['users'] = _table(
      'users',
      'public',
      users,
      indexes: [
        const SqlIndex(
          name: 'users_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(
          name: 'users_username_key',
          columns: ['username'],
          unique: true,
        ),
        const SqlIndex(
          name: 'users_email_key',
          columns: ['email'],
          unique: true,
        ),
      ],
    );
    social.tables['posts'] = _table(
      'posts',
      'public',
      posts,
      indexes: [
        const SqlIndex(
          name: 'posts_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'posts_author_id_idx', columns: ['author_id']),
      ],
    );
    social.tables['comments'] = _table(
      'comments',
      'public',
      comments,
      indexes: [
        const SqlIndex(
          name: 'comments_pkey',
          columns: ['id'],
          primary: true,
          unique: true,
        ),
        const SqlIndex(name: 'comments_post_id_idx', columns: ['post_id']),
      ],
    );

    // Foreign keys, triggers and functions are SQL-only metadata, so they have
    // no counterpart in the two sample JSON files.
    library.tables['books']!.relations.add(
      const SqlRelation(
        name: 'books_publisher_id_fkey',
        column: 'publisher_id',
        foreignSchema: 'public',
        foreignTable: 'publishers',
        foreignColumn: 'id',
        onUpdate: 'CASCADE',
        onDelete: 'SET NULL',
      ),
    );
    social.tables['posts']!.relations.add(
      const SqlRelation(
        name: 'posts_author_id_fkey',
        column: 'author_id',
        foreignSchema: 'public',
        foreignTable: 'users',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
    );
    social.tables['comments']!.relations.addAll(const <SqlRelation>[
      SqlRelation(
        name: 'comments_post_id_fkey',
        column: 'post_id',
        foreignSchema: 'public',
        foreignTable: 'posts',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
      SqlRelation(
        name: 'comments_author_id_fkey',
        column: 'author_id',
        foreignSchema: 'public',
        foreignTable: 'users',
        foreignColumn: 'id',
        onDelete: 'CASCADE',
      ),
    ]);

    library.tables['books']!.triggers.add(
      const SqlTrigger(
        name: 'books_updated_at',
        timing: 'BEFORE',
        events: <String>['UPDATE'],
        statement: 'EXECUTE FUNCTION set_updated_at()',
      ),
    );
    social.tables['users']!.triggers.add(
      const SqlTrigger(
        name: 'users_updated_at',
        timing: 'BEFORE',
        events: <String>['UPDATE'],
        statement: 'EXECUTE FUNCTION set_updated_at()',
      ),
    );
    social.tables['posts']!.triggers.add(
      const SqlTrigger(
        name: 'posts_search_vector',
        timing: 'AFTER',
        events: <String>['INSERT', 'UPDATE'],
        statement: 'EXECUTE FUNCTION posts_search_vector_refresh()',
      ),
    );

    library.functions['set_updated_at'] = const SqlFunction(
      name: 'set_updated_at',
      schemaName: 'public',
      arguments: '()',
      returnType: 'trigger',
      language: 'plpgsql',
      definition: 'CREATE FUNCTION public.set_updated_at() RETURNS trigger\n'
          'LANGUAGE plpgsql AS \$\$\n'
          'BEGIN\n'
          '  NEW.updated_at := now();\n'
          '  RETURN NEW;\n'
          'END;\n'
          '\$\$;',
    );
    library.functions['search_books'] = const SqlFunction(
      name: 'search_books',
      schemaName: 'public',
      arguments: '(needle text)',
      returnType: 'SETOF books',
      language: 'sql',
      definition: 'CREATE FUNCTION public.search_books(needle text)\n'
          'RETURNS SETOF books\n'
          'LANGUAGE sql STABLE AS \$\$\n'
          '  SELECT * FROM books\n'
          '  WHERE title ILIKE \'%\' || needle || \'%\';\n'
          '\$\$;',
    );
    social.functions['posts_search_vector_refresh'] = const SqlFunction(
      name: 'posts_search_vector_refresh',
      schemaName: 'public',
      arguments: '()',
      returnType: 'trigger',
      language: 'plpgsql',
      definition:
          'CREATE FUNCTION public.posts_search_vector_refresh() RETURNS trigger\n'
          'LANGUAGE plpgsql AS \$\$\n'
          'BEGIN\n'
          '  NEW.search_vector := to_tsvector(NEW.content);\n'
          '  RETURN NEW;\n'
          'END;\n'
          '\$\$;',
    );

    // Partition metadata is SQL-only, so it has no counterpart in the two
    // sample JSON files.
    library.tables['books']!.partitions.addAll(const <SqlPartition>[
      SqlPartition(
        name: 'books_2022',
        strategy: 'RANGE',
        bounds: "FOR VALUES FROM ('2022-01-01') TO ('2023-01-01')",
        rowCount: 1,
        sizeKb: 24,
      ),
      SqlPartition(
        name: 'books_2023',
        strategy: 'RANGE',
        bounds: "FOR VALUES FROM ('2023-01-01') TO ('2024-01-01')",
        rowCount: 1,
        sizeKb: 16,
      ),
    ]);

    databases = [
      SqlDatabase('library', <String, SqlSchema>{'public': library}),
      SqlDatabase('social_networks', <String, SqlSchema>{'public': social}),
    ];
  }

  SqlTable _table(
    String name,
    String schema,
    List<Map<String, dynamic>> maps, {
    List<SqlIndex> indexes = const <SqlIndex>[],
  }) {
    final rows = [
      for (final map in maps) SqlRow.fromMap(Map<String, dynamic>.from(map)),
    ];
    return SqlTable(
      name: name,
      schemaName: schema,
      rows: rows,
      columns: _columnsFrom(rows),
      indexes: List<SqlIndex>.from(indexes),
      rowCount: rows.length,
    );
  }

  List<SqlColumn> _columnsFrom(List<SqlRow> rows) {
    final columns = <SqlColumn>[
      const SqlColumn(
        name: 'id',
        type: 'TEXT',
        nullable: false,
        isPrimaryKey: true,
      ),
    ];
    for (final row in rows) {
      for (final entry in row.data.entries) {
        if (columns.any((c) => c.name == entry.key)) continue;
        columns.add(
          SqlColumn(
            name: entry.key,
            type: _inferType(entry.value),
            nullable: entry.value == null,
          ),
        );
      }
    }
    return columns;
  }

  String _inferType(dynamic value) {
    if (value is bool) return 'BOOLEAN';
    if (value is int) return 'INTEGER';
    if (value is num) return 'NUMERIC';
    if (value is List) return 'TEXT[]';
    if (value is Map) return 'JSONB';
    return 'TEXT';
  }

  @override
  SqlQueryResult findRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options,
  ) {
    final target = getTable(db, schema, table);
    if (target == null) return const SqlQueryResult();
    // Sample rows are already in memory, so the timing is the mirror query
    // itself (microseconds) rather than a server round-trip.
    return queryTable(target, options, timed: true);
  }

  @override
  Future<SqlQueryResult> loadRows(
    String db,
    String schema,
    String table,
    SqlQueryOptions options, {
    bool force = false,
  }) async {
    final result = findRows(db, schema, table, options);
    getTable(db, schema, table)?.lastQueryMs = result.executionTimeMs;
    return result;
  }

  @override
  Future<SqlQueryResult> executeSql(
    String sql, {
    String? db,
    String? schema,
    int? maxRows,
    int? offset,
  }) async {
    // Comments above the statement must not stop the SELECT from parsing
    // (paging and the LIMIT/OFFSET clauses depend on this match).
    final statement = stripLeadingSqlComments(normalizeSqlStatement(sql));
    final pageOffset = offset ?? 0;
    final lower = statement.toLowerCase();

    if (lower == 'show databases' || lower == 'show databases;') {
      final rows = databases
          .map((d) => SqlRow(d.name, <String, dynamic>{'database': d.name}))
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }
    if (lower.startsWith('show schemas')) {
      final target = _databaseNamed(
        db ?? _databaseFromShow(statement) ?? 'library',
      );
      final rows = (target?.schemaList ?? <SqlSchema>[])
          .map((s) => SqlRow(s.name, <String, dynamic>{'schema': s.name}))
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }
    if (lower.startsWith('show tables')) {
      final target = _databaseNamed(
        db ?? _databaseFromShow(statement) ?? 'library',
      );
      final schemaName = schema ?? 'public';
      final rows = (target?.schema(schemaName)?.tableList ?? <SqlTable>[])
          .map(
            (t) => SqlRow(t.name, <String, dynamic>{
              'table': t.name,
              'schema': t.schemaName,
              'type': t.isView ? 'VIEW' : 'TABLE',
            }),
          )
          .toList();
      return SqlQueryResult(rows: rows, totalCount: rows.length);
    }

    final match = RegExp(
      r'^select\s+(.+?)\s+from\s+([A-Za-z0-9_.`"]+)(?:\s+where\s+(.+?))?'
      r'(?:\s+order\s+by\s+(.+?))?(?:\s+limit\s+(\d+))?'
      r'(?:\s+offset\s+(\d+))?$',
      caseSensitive: false,
    ).firstMatch(statement);
    if (match == null) {
      return const SqlQueryResult(
        message:
            'Only SELECT and SHOW statements are available in sample data.',
      );
    }

    final target = _resolveTable(match.group(2)!, db: db, schema: schema);
    if (target == null) {
      return const SqlQueryResult(message: 'Unknown table in sample data.');
    }
    final parsedLimit = int.tryParse(match.group(5) ?? '');
    final parsedOffset = int.tryParse(match.group(6) ?? '') ?? 0;
    final effectiveOffset = parsedOffset + pageOffset;
    final options = SqlQueryOptions(
      columns: match.group(1)!.trim(),
      where: match.group(3) ?? '',
      orderBy: match.group(4) ?? '',
      limit: _boundedLimit(parsedLimit, maxRows),
      offset: effectiveOffset,
    );
    final result = queryTable(target, options, timed: true);
    if (maxRows == null) return result;

    // An explicit LIMIT defines the end of the logical result set; without one
    // the whole filtered table is the result. Page offsets stack with the
    // statement's own OFFSET so paging never escapes the user's query.
    final userEnd =
        parsedLimit == null ? result.totalCount : parsedOffset + parsedLimit;
    final logicalTotal =
        userEnd < result.totalCount ? userEnd : result.totalCount;
    return SqlQueryResult(
      rows: result.rows,
      totalCount: logicalTotal,
      executionTimeMs: result.executionTimeMs,
      columns: result.columns,
      hasMore: effectiveOffset + result.rows.length < logicalTotal,
      totalIsExact: true,
    );
  }

  int _boundedLimit(int? requested, int? maxRows) {
    // No cap and no LIMIT means "every row" — the export-everything path calls
    // `executeSql` without `maxRows`. `queryTable` treats 0 as unlimited.
    final limit = requested ?? maxRows ?? 0;
    if (maxRows != null && limit > maxRows) return maxRows;
    return limit;
  }

  SqlDatabase? _databaseNamed(String name) {
    for (final database in databases) {
      if (database.name.toLowerCase() == name.toLowerCase()) return database;
    }
    return null;
  }

  String? _databaseFromShow(String statement) {
    final match = RegExp(
      r'\bfrom\s+([A-Za-z0-9_]+)',
      caseSensitive: false,
    ).firstMatch(statement);
    return match?.group(1);
  }

  SqlTable? _resolveTable(String raw, {String? db, String? schema}) {
    final parts = raw
        .replaceAll('`', '')
        .replaceAll('"', '')
        .split('.')
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    if (parts.length >= 3) {
      return _databaseNamed(parts[parts.length - 3])
          ?.table(parts[parts.length - 2], parts.last);
    }
    if (parts.length == 2) {
      final database = _databaseNamed(db ?? 'library');
      return database?.table(parts.first, parts.last) ??
          database?.table('public', parts.last);
    }
    for (final database in databases) {
      final found = database.table(schema ?? 'public', parts.first);
      if (found != null) return found;
    }
    return null;
  }

  @override
  Future<SqlImportResult> importRows(
    String db,
    String schema,
    String table,
    List<Map<String, dynamic>> rows, {
    SqlImportMode mode = SqlImportMode.append,
    SqlImportConflict conflict = SqlImportConflict.keepLast,
    SqlImportProgressCallback? onProgress,
  }) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $db.$schema.$table');
    if (!target.canEdit) {
      throw StateError('Table $table is read-only (no primary key).');
    }
    final pk = target.primaryKey;
    final cleared = mode == SqlImportMode.replace;
    if (cleared) target.rows.clear();
    final byId = <String, SqlRow>{for (final row in target.rows) row.id: row};
    var written = 0;
    var skipped = 0;
    for (var i = 0; i < rows.length; i++) {
      final values = rows[i];
      final data = Map<String, dynamic>.from(values);
      final rawId = data[pk];
      final id = rawId == null || rawId.toString().isEmpty
          ? generateId()
          : rawId.toString();
      data[pk] = id;
      final existing = byId[id];
      if (existing != null) {
        if (conflict == SqlImportConflict.keepFirst) {
          skipped++;
        } else {
          existing.data
            ..clear()
            ..addAll(data);
          written++;
        }
      } else {
        final row = SqlRow(id, data);
        target.rows.add(row);
        byId[id] = row;
        written++;
      }
      final done = i + 1;
      onProgress?.call(done, rows.length);
      // Let the shell paint the progress bar during large local imports.
      if (done % 25 == 0 && done < rows.length) {
        await Future<void>.delayed(Duration.zero);
      }
    }
    target.rowCount = target.rows.length;
    _syncColumns(target);
    notifyChanged();
    return SqlImportResult(
      written: written,
      skipped: skipped,
      cleared: cleared,
    );
  }

  @override
  Future<SqlRow> insertRow(
    String db,
    String schema,
    String table,
    Map<String, dynamic> values,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $db.$schema.$table');
    if (!target.canInsert) {
      throw StateError('Table $table is a view and cannot be written to.');
    }
    final data = Map<String, dynamic>.from(values);
    if (target.hasPrimaryKey) {
      data.putIfAbsent(target.primaryKey, () => generateId());
    }
    // Without a primary key there is no id to key the row on; the values
    // themselves are the row, and it is not separately addressable.
    final id = target.hasPrimaryKey ? data[target.primaryKey].toString() : '';
    final row = SqlRow(id, data);
    target.rows.insert(0, row);
    target.rowCount = target.rows.length;
    _syncColumns(target);
    notifyChanged();
    return row;
  }

  @override
  Future<bool> updateRow(
    String db,
    String schema,
    String table,
    String rowId,
    Map<String, dynamic> values,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null || !target.canEdit) return false;
    for (final row in target.rows) {
      if (row.id == rowId) {
        row.data.addAll(values);
        row.data[target.primaryKey] = rowId;
        _syncColumns(target);
        notifyChanged();
        return true;
      }
    }
    return false;
  }

  @override
  Future<bool> deleteRow(
    String db,
    String schema,
    String table,
    String rowId,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null || !target.canEdit) return false;
    final before = target.rows.length;
    target.rows.removeWhere((row) => row.id == rowId);
    target.rowCount = target.rows.length;
    final removed = before - target.rows.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  void _syncColumns(SqlTable table) {
    for (final row in table.rows) {
      for (final key in row.data.keys) {
        if (!table.columns.any((c) => c.name == key)) {
          table.columns.add(
            SqlColumn(name: key, type: _inferType(row.data[key])),
          );
        }
      }
    }
  }

  @override
  Future<void> createDatabase(String name) async {
    if (getDatabase(name) != null) {
      throw StateError('Database already exists: $name');
    }
    databases.add(
      SqlDatabase(name, <String, SqlSchema>{'public': SqlSchema('public')}),
    );
    notifyChanged();
  }

  @override
  Future<void> dropDatabase(String name) async {
    databases.removeWhere((db) => db.name == name);
    notifyChanged();
  }

  @override
  Future<void> createTable(String db, String schema, String name) async {
    final target = getSchema(db, schema) ??
        (getDatabase(db)?.schemas['public'] ??
            (throw StateError('Unknown database: $db')));
    if (target.tables.containsKey(name)) {
      throw StateError('Table already exists: $name');
    }
    final table = SqlTable(
      name: name,
      schemaName: target.name,
      columns: const <SqlColumn>[
        SqlColumn(
          name: 'id',
          type: 'TEXT',
          nullable: false,
          isPrimaryKey: true,
        ),
      ],
      indexes: <SqlIndex>[
        SqlIndex(
          name: '${name}_pkey',
          columns: const ['id'],
          primary: true,
          unique: true,
        ),
      ],
    );
    target.tables[name] = table;
    notifyChanged();
  }

  @override
  Future<void> dropTable(String db, String schema, String name) async {
    getSchema(db, schema)?.tables.remove(name);
    notifyChanged();
  }

  @override
  Future<void> renameTable(
    String db,
    String schema,
    String oldName,
    String newName,
  ) async {
    final target = getSchema(db, schema);
    final table = target?.tables.remove(oldName);
    if (table == null) throw StateError('Unknown table: $oldName');
    target!.tables[newName] = table;
    notifyChanged();
  }

  @override
  Future<void> createView(
    String db,
    String schema,
    String name,
    String definition,
  ) async {
    final target = getSchema(db, schema);
    if (target == null) throw StateError('Unknown schema: $db.$schema');
    target.tables[name] = SqlTable(
      name: name,
      schemaName: schema,
      isView: true,
      viewDefinition: viewSelectStatement(definition),
    );
    notifyChanged();
  }

  @override
  Future<void> updateView(
    String db,
    String schema,
    String name,
    String definition,
  ) async {
    final table = getTable(db, schema, name);
    if (table == null) throw StateError('Unknown view: $name');
    table.viewDefinition = viewSelectStatement(definition);
    notifyChanged();
  }

  @override
  Future<SqlIndex> createIndex(
    String db,
    String schema,
    String table,
    String name,
    List<String> columns, {
    bool unique = false,
  }) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.indexes.any((index) => index.name == name)) {
      throw StateError('Index already exists: $name');
    }
    final index = SqlIndex(name: name, columns: columns, unique: unique);
    target.indexes.add(index);
    notifyChanged();
    return index;
  }

  @override
  Future<bool> dropIndex(
    String db,
    String schema,
    String table,
    String name,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) return false;
    final before = target.indexes.length;
    target.indexes.removeWhere((index) => index.name == name);
    final removed = before - target.indexes.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  SqlTable _partitionTarget(String db, String schema, String table) {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.isView) throw StateError('Views cannot be partitioned: $table');
    return target;
  }

  @override
  Future<SqlPartition> createPartition(
    String db,
    String schema,
    String table,
    String name, {
    required String strategy,
    required String bounds,
  }) async {
    final target = _partitionTarget(db, schema, table);
    final trimmed = name.trim();
    if (trimmed.isEmpty) throw StateError('Partition name is required');
    if (target.partitions.any((partition) => partition.name == trimmed)) {
      throw StateError('Partition already exists: $trimmed');
    }
    final partition = SqlPartition(
      name: trimmed,
      strategy: strategy,
      bounds: bounds.trim(),
    );
    target.partitions.add(partition);
    notifyChanged();
    return partition;
  }

  @override
  Future<bool> renamePartition(
    String db,
    String schema,
    String table,
    String oldName,
    String newName,
  ) async {
    final target = _partitionTarget(db, schema, table);
    final trimmed = newName.trim();
    if (trimmed.isEmpty) throw StateError('Partition name is required');
    if (target.partitions.any((partition) => partition.name == trimmed)) {
      throw StateError('Partition already exists: $trimmed');
    }
    final index = target.partitions.indexWhere((p) => p.name == oldName);
    if (index < 0) return false;
    final old = target.partitions[index];
    target.partitions[index] = old.copyWith(name: trimmed);
    notifyChanged();
    return true;
  }

  @override
  Future<bool> dropPartition(
    String db,
    String schema,
    String table,
    String name,
  ) async {
    final target = _partitionTarget(db, schema, table);
    final before = target.partitions.length;
    target.partitions.removeWhere((partition) => partition.name == name);
    final removed = before - target.partitions.length;
    if (removed > 0) notifyChanged();
    return removed > 0;
  }

  @override
  Future<void> applyColumnChange(
    String db,
    String schema,
    String table,
    SqlColumnChange change,
  ) async {
    final target = getTable(db, schema, table);
    if (target == null) throw StateError('Unknown table: $table');
    if (target.isView) {
      throw StateError('Cannot change columns of view: $table');
    }
    final name = change.column.name.trim();
    if (name.isEmpty) throw StateError('Column name is required');

    switch (change.kind) {
      case SqlColumnChangeKind.add:
        if (target.column(name) != null) {
          throw StateError('Column already exists: $name');
        }
        target.columns.add(change.column.copyWith(name: name));
        _setSampleDefault(target, name, change.column.defaultValue);
        break;
      case SqlColumnChangeKind.edit:
        final original = change.original;
        if (original == null) throw StateError('Missing original column');
        final index = target.columns.indexWhere((c) => c.name == original.name);
        if (index < 0) throw StateError('Unknown column: ${original.name}');
        if (name != original.name && target.column(name) != null) {
          throw StateError('Column already exists: $name');
        }
        target.columns[index] = change.column.copyWith(name: name);
        if (name != original.name) {
          for (final row in target.rows) {
            final hadValue = row.data.containsKey(original.name);
            final value = row.data.remove(original.name);
            if (hadValue) row.data[name] = value;
          }
          if (target.primaryKey == original.name) target.primaryKey = name;
          for (final index in target.indexes) {
            final at = index.columns.indexOf(original.name);
            if (at >= 0) index.columns[at] = name;
          }
        }
        final clearedDefault = original.defaultValue != null &&
            (change.column.defaultValue == null ||
                change.column.defaultValue!.trim().isEmpty);
        if (clearedDefault) {
          for (final row in target.rows) {
            if (row.data.containsKey(name)) row.data[name] = null;
          }
        }
        _setSampleDefault(target, name, change.column.defaultValue);
        break;
      case SqlColumnChangeKind.delete:
        if (target.primaryKey == name) {
          throw StateError('Cannot delete primary key column: $name');
        }
        target.columns.removeWhere((c) => c.name == name);
        for (final row in target.rows) {
          row.data.remove(name);
        }
        break;
    }
    _syncColumns(target);
    target.rowCount = target.rows.length;
    notifyChanged();
  }

  void _setSampleDefault(SqlTable table, String name, String? raw) {
    if (raw == null || raw.trim().isEmpty) return;
    final value = _parseSampleLiteral(raw);
    if (value == null) return;
    for (final row in table.rows) {
      row.data.putIfAbsent(name, () => value);
    }
  }

  dynamic _parseSampleLiteral(String raw) {
    final text = raw.trim();
    if (text.length >= 2 && text.startsWith("'") && text.endsWith("'")) {
      return text.substring(1, text.length - 1).replaceAll("''", "'");
    }
    final upper = text.toUpperCase();
    if (upper == 'TRUE') return true;
    if (upper == 'FALSE') return false;
    final integer = int.tryParse(text);
    if (integer != null) return integer;
    final number = double.tryParse(text);
    if (number != null) return number;
    return text;
  }

  @override
  Future<void> reload() async {
    seedSampleData();
    notifyChanged();
  }

  @override
  Future<void> dispose() async {}
}
