/// The server rejects unused fragments and unknown fields, so every query only gets the fragments it uses.
nonisolated enum ZdfQueries {
    private static let videoFragments = """
    fragment Img on ImagePropertyConnection { layouts { dim384X216 dim768X432 dim1280X720 dim1920X1080 } }
    fragment Vid on Video {
      canonical title editorialDate contentType currentMediaType
      teaser { title description imageWithoutLogo { ...Img } }
      episodeInfo { episodeNumber }
      smartCollection { title }
      contentOwner { title }
      availability { fskBlocked vod { visibleTo fsk } }
      currentMedia { nodes {
        ptmdTemplate
        ... on VodMedia { vodMediaType duration geoLocation }
        ... on LiveMedia { tvService }
      } }
    }
    """

    private static let teaserFragments = videoFragments + """

    fragment Teaser on TeaserDocument {
      __typename
      ... on Video { ...Vid }
      ... on ISmartCollection { canonical title teaser { title description imageWithoutLogo { ...Img } } contentOwner { title } }
      ... on ISeriesSmartCollection { countSeasons }
      ... on MovieSmartCollection { video { ...Vid } }
    }
    """

    static let home = """
    query Home($canonical: String!, $rows: Int, $teasers: Int) {
      curatedCollectionByCanonical(canonical: $canonical) {
        modules(first: $rows) { nodes {
          __typename
          ... on StaticHorizontalCluster { id title items(first: $teasers) { nodes { ...Teaser } } }
        } }
      }
    }

    """ + teaserFragments

    static let category = """
    query Category($collectionId: String!, $input: MetaCollectionContentInput!) {
      metaCollectionContent(collectionId: $collectionId, input: $input) {
        tabs { id label }
        pageInfo { hasNextPage endCursor }
        smartCollections { ...Teaser }
      }
    }

    """ + teaserFragments

    static let series = """
    query Series($canonical: String!, $seasonIndex: Int = 0, $first: Int = 24, $after: Cursor) {
      smartCollectionByCanonical(canonical: $canonical) {
        teaser { description }
        ... on ISeriesSmartCollection {
          seasonList: seasons { nodes { number title } }
          seasons(first: 1, offset: $seasonIndex) { nodes {
            episodes(first: $first, after: $after, sortBy: [{field: EDITORIAL_DATE, direction: DESC}]) {
              pageInfo { hasNextPage endCursor }
              nodes { ...Vid }
            }
          } }
        }
      }
    }

    """ + videoFragments

    static let video = """
    query Video($canonical: String!) {
      videoByCanonical(canonical: $canonical) { ...Vid sharingUrl }
    }

    """ + videoFragments

    static let search = """
    query Search($query: String!, $first: Int) {
      searchDocuments(query: $query, first: $first) {
        results { item { ...Teaser } }
      }
    }

    """ + teaserFragments
}
