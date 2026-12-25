#import "MWGLTFLoader.h"

SCNScene * _Nullable MWLoadGLTFScene(NSURL *url, NSError * _Nullable * _Nullable error) {
    GLTFAsset *asset = [GLTFAsset assetWithURL:url options:@{} error:error];
    if (asset == nil) {
        return nil;
    }

    GLTFSCNSceneSource *source = [[GLTFSCNSceneSource alloc] initWithAsset:asset];
    return source.defaultScene;
}
