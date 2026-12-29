/// Native builds keep the encrypted token store in memory after the first read.
///
/// On the web, tokens are shared between browser tabs through localStorage, so
/// a revision marker lets every tab detect external rotations or sign-outs.
String? readTokenStoreRevision() => null;

String? bumpTokenStoreRevision() => null;
